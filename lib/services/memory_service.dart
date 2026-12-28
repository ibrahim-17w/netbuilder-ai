import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/build_record.dart';
import '../models/build_attempt.dart';
import '../models/chat_message.dart';
import '../models/environment_profile.dart';
import '../models/network_intent.dart';
import 'concept_knowledge.dart';
import 'counted_addition.dart';
import 'learned_answers_service.dart';
import 'misparse_ledger.dart';
import 'phrasing_memory_service.dart';
import 'plan_repair_service.dart';
import 'repair_learning_service.dart';
import 'semantic/semantic_encoder_service.dart';
import 'semantic/semantic_vector_index.dart';
import 'stored_privacy.dart';
import 'local_plan_diff.dart';
import 'session_state.dart';
import 'secret_vault.dart';
import 'unified_knowledge_store.dart';

/// On-device learning memory: builds + rules + preferences + chat.
/// SQLite file stays on device; nothing is uploaded.
class MemoryService extends ChangeNotifier {
  Database? _db;
  final Database? injected; // for tests
  Future<void>? _knowledgeSyncFuture;
  bool _requestedStaticKnowledge = false;
  MemoryService({this.injected});

  /// How many chat turns are kept. Older turns are pruned on insert so a
  /// Oldest messages beyond this are pruned so a very long conversation
  /// cannot grow the memory DB without bound. Raised from 200 to 5000 when
  /// the chat gained a real context window: the old value, together with a
  /// 60-message load and a 20-turn send cap, is why the assistant forgot a
  /// request made at the start of a session.
  static const chatRetention = 5000;

  bool get ready => _db != null || injected != null;
  Database? get _active => injected ?? _db;

  /// Active SQLite executor for local knowledge/RAG queries.
  DatabaseExecutor? get knowledgeDb {
    final db = _active;
    if (db != null && !_requestedStaticKnowledge) {
      _requestedStaticKnowledge = true;
      // Static text isn't needed to open Files, Projects, or Labs. Queue its
      // index only when retrieval is actually requested; the in-memory
      // built-ins remain available and direct FTS searches join this work.
      unawaited(Future<void>(() => UnifiedKnowledgeStore.syncStaticCorpus(db)));
    }
    return db;
  }

  /// The live store, for tests that assert on rows behind the service.
  @visibleForTesting
  Database? get databaseForTest => _active;

  Future<void> init() async {
    if (injected != null) return;
    if (_db != null) return;
    // Desktop (Windows/Linux): use ffi. Mobile: default factory.
    try {
      if (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux) {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
      }
    } catch (_) {
      // ignore, fall back to default factory
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, 'netbuilder', 'memory.db');
    _db = await _openStore(path);
    try {
      await migrateStoredPrivacy();
    } catch (_) {
      // Keep history available; migration retries on next launch and never
      // removes plaintext credentials before their secure copy is verified.
      privacyError =
          'Some older credentials could not be moved to secure storage. '
          'Check secure storage and restart the app to finish protecting history.';
    }
    await _refreshPhrasingIndex();
    // Learned phrases are still hydrated for offline chat. The built-in
    // corpus is much larger and is indexed on first retrieval, not at boot.
    notifyListeners();
    final syncFuture = _syncDynamicKnowledge();
    _knowledgeSyncFuture = syncFuture;
    unawaited(
      syncFuture.whenComplete(() {
        if (identical(_knowledgeSyncFuture, syncFuture)) {
          _knowledgeSyncFuture = null;
        }
      }),
    );
  }

  /// Open [path], and if the store on disk cannot be opened, preserve it and
  /// start a clean one beside it.
  ///
  /// WHY THIS EXISTS: a killed process left a migration half-applied - the
  /// `learned_answer` table created, the version counter not advanced - so
  /// every launch after that re-ran the same `CREATE TABLE`, threw, and
  /// `main.dart` swallowed it. The app ran with no store at all: nothing was
  /// written, the conversation list stayed empty, and nothing anywhere said
  /// why. Losing every lab and every chat to a schema hiccup is not an
  /// acceptable failure mode when the file is still sitting right there.
  static Future<Database> _openStore(String path) async {
    // An orphaned journal may contain the only copy of committed history.
    // Never let a fresh database open at that basename and consume it.
    if (!await File(path).exists()) {
      for (final suffix in const ['-wal', '-shm', '-journal']) {
        final type = await FileSystemEntity.type(
          '$path$suffix',
          followLinks: false,
        );
        if (type != FileSystemEntityType.notFound) {
          throw StateError('Memory database is missing but a journal remains.');
        }
      }
    }
    Object? failure;
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        return await _openAt(path);
      } catch (error) {
        failure = error;
        // A second instance (or a file scanner) can hold the store for a
        // moment. Retry those errors; moving a live database aside would
        // split one history across two files.
        if (!_isTransientOpenError(error) || attempt == 3) break;
        await Future<void>.delayed(Duration(milliseconds: 120 << attempt));
      }
    }
    if (failure != null && _isTransientOpenError(failure)) {
      throw StateError(
        'The memory database is still in use. Close other NetBuilder '
        'windows, then retry. ($failure)',
      );
    }
    // Do not rename or replace an unreadable store automatically. A failed
    // restore must not turn a recovery opportunity into an empty history.
    throw StateError('Could not open the existing memory database. ($failure)');
  }

  static bool _isTransientOpenError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('database is locked') ||
        text.contains('database is busy') ||
        text.contains('database table is locked') ||
        text.contains('access is denied') ||
        text.contains('being used by another process') ||
        text.contains('used by another process');
  }

  static Future<Database> _openAt(String path) async {
    final db = await openDatabase(
      path,
      version: 16,
      // PRAGMA assignments return a row in SQLite. Android's sqflite plugin
      // requires rawQuery for statements with a result, while the FFI backend
      // happens to accept execute and hid this startup failure in tests.
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA secure_delete = ON');
        // The store is opened from the app's private support directory, never
        // a network share, which is what makes WAL safe here. It is also the
        // difference between a second window waiting and failing outright
        // with "database is locked".
        await db.rawQuery('PRAGMA busy_timeout = 5000');
        await db.rawQuery('PRAGMA journal_mode = WAL');
        // WAL makes NORMAL crash-safe (no corruption, at most the last
        // transaction is lost to a power cut) and far cheaper per write
        // than FULL's fsync-per-commit; this store also keeps automatic
        // recovery points. A bigger page cache and memory temp store keep
        // the 10k-row retrieval sweeps off disk.
        await db.rawQuery('PRAGMA synchronous = NORMAL');
        await db.rawQuery('PRAGMA cache_size = -8000');
        await db.rawQuery('PRAGMA temp_store = MEMORY');
        // WAL keeps committed pages in the -wal file until a checkpoint, so
        // secure_delete alone no longer puts a deleted row's bytes beyond
        // reach on disk. Truncating on open discards whatever the previous
        // session left behind.
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      },
      onCreate: (db, v) async {
        await _create(db);
        await _createStoreMeta(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async =>
          _upgrade(db, oldVersion, newVersion),
      // Let SQLite maintain its own planner statistics when it judges them
      // stale - cheap insurance for the hot sweeps on a grown library.
      onOpen: (db) async {
        await _createPlanCheckpoints(db);
        await _createStoreMeta(db);
        try {
          await db.rawQuery('PRAGMA optimize');
        } catch (_) {}
      },
    );
    return db;
  }

  /// The whole migration chain from [oldVersion] to the current schema.
  ///
  /// Every step is re-runnable on purpose: the app is killed mid-migration
  /// more often than not, SQLite does not roll a half-applied change back the
  /// way the version counter suggests, and a schema that can only be applied
  /// once leaves the store permanently unopenable afterwards.
  static Future<void> _upgrade(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    {
      if (oldVersion < 2) {
        await _addColumnIfMissing(
          db,
          'builds',
          'status',
          "ALTER TABLE builds ADD COLUMN status TEXT NOT NULL "
              "DEFAULT 'verified'",
        );
        await db.execute('''
CREATE TABLE IF NOT EXISTS attempts(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 buildId INTEGER,
 projectName TEXT NOT NULL,
 instruction TEXT NOT NULL,
 intentJson TEXT NOT NULL,
 target TEXT NOT NULL,
 status TEXT NOT NULL DEFAULT 'planned',
 failureKind TEXT,
 failureDetail TEXT,
 evidenceJson TEXT,
 correction TEXT,
 createdAt TEXT NOT NULL,
 updatedAt TEXT NOT NULL
)''');
      }
      if (oldVersion < 3) {
        await db.execute(_chatTableSql);
      }
      if (oldVersion < 4) {
        // Existing rows become one conversation called "default", which is
        // what they effectively already were: a single transcript.
        await _addColumnIfMissing(
          db,
          'chat',
          'conversation',
          "ALTER TABLE chat ADD COLUMN conversation TEXT NOT NULL "
              "DEFAULT 'default'",
        );
      }
      if (oldVersion < 5) {
        // Real conversation records (title, project, summary, structured
        // state) and the exact change log "undo that" reads from.
        await db.execute(_conversationsTableSql);
        await db.execute(_changesTableSql);
        await db.execute(_changesIndexSql);
      }
      if (oldVersion < 6) {
        // Learned English phrasings (see [PhrasingMemoryService]).
        await db.execute(_phrasingTableSql);
      }
      if (oldVersion < 7) {
        // Which model answered each turn (see [ChatMessage.source]): the
        // provider status belongs to the turn, not to the app's current
        // settings, which may have changed since.
        await _addColumnIfMissing(
          db,
          'chat',
          'source',
          "ALTER TABLE chat ADD COLUMN source TEXT NOT NULL DEFAULT ''",
        );
      }
      if (oldVersion < 8) {
        // Answers learned from keyed-model replies (see
        // [LearnedAnswers]): question -> answer, replayed offline.
        await db.execute(_learnedAnswerTableSql);
        await db.execute(_learnedAnswerIndexSql);
      }
      if (oldVersion < 9) {
        // The remembered environment (venue, scale, budget, skill) the
        // advisor used to re-derive from every message and forget.
        await db.execute(_envProfileTableSql);
      }
      if (oldVersion < 10) {
        // Answers to clarifying questions, remembered so the same person
        // is never asked the same thing twice (see [ClarificationService]).
        await db.execute(_clarificationAnswerTableSql);
      }
      if (oldVersion < 11) {
        // Questions the offline material could not answer. The pilot's
        // ranked backlog: which topics to teach [OfflineKnowledge] next,
        // grown from real misses instead of guesses.
        await db.execute(_openQuestionTableSql);
      }
      if (oldVersion < 12) {
        // Plan version history: a stable project key shared by every
        // version of one project, and the build id a version was edited
        // from. Both are nullable on purpose - legacy rows keep working
        // with the project name as their implicit identity.
        //
        // A half-applied store can be missing the builds table entirely
        // (the exact state the recovery tests hold), so the table is
        // ensured first and the columns then only added when absent. On a
        // real store the CREATE is a no-op and the columns exist already.
        await db.execute('''
CREATE TABLE IF NOT EXISTS builds(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 projectName TEXT NOT NULL,
 instruction TEXT NOT NULL,
 intentJson TEXT NOT NULL,
 target TEXT NOT NULL,
 success INTEGER NOT NULL DEFAULT 1,
 status TEXT NOT NULL DEFAULT 'verified',
 error TEXT,
 fix TEXT,
 createdAt TEXT NOT NULL,
 projectKey TEXT NOT NULL DEFAULT '',
 parentVersion INTEGER
)''');
        await _addColumnIfMissing(
          db,
          'builds',
          'projectKey',
          "ALTER TABLE builds ADD COLUMN projectKey TEXT NOT NULL DEFAULT ''",
        );
        await _addColumnIfMissing(
          db,
          'builds',
          'parentVersion',
          'ALTER TABLE builds ADD COLUMN parentVersion INTEGER',
        );
      }
      if (oldVersion < 13) {
        // Concept knowledge: what was learned, organized by the THING the
        // knowledge is about, so a paraphrase retrieves what the exact
        // wording learned (see [ConceptKnowledge]). The exact-question
        // replay store (learned_answer) is untouched - this table is the
        // tier under it.
        await db.execute(_knowledgeConceptTableSql);
        await db.execute(_knowledgeConceptIndexSql);
      }
      if (oldVersion < 14) {
        // No schema change: the indexes the hot queries have always needed.
        // Re-runnable like every step above, and a no-op on a store that
        // already has them.
        await _createHotIndexes(db);
      }
      if (oldVersion < 15) {
        // Migrate the table shape, not the derived built-in search cache.
        await UnifiedKnowledgeStore.ensureFts5(db);
      }
      if (oldVersion < 16) {
        // No schema change: two more hot-query indexes (attempts by build,
        // clarifications by question). Re-runnable like every step above.
        await _createHotIndexes(db);
      }
    }
  }

  /// Run [alter] only when [column] is not already on [table].
  ///
  /// Every migration here must be re-runnable. The app is killed mid-migration
  /// far more often than not - a crash, a laptop lid, a forced update - and
  /// SQLite does not roll a half-applied schema change back the way the
  /// version counter suggests. A table created but a counter never advanced
  /// left the store permanently unopenable: the next launch re-ran the same
  /// `CREATE TABLE`, threw, and the app ran silently with no memory at all.
  static Future<void> _addColumnIfMissing(
    DatabaseExecutor db,
    String table,
    String column,
    String alter,
  ) async {
    // BOTH sides normalize: SQLite column names are case-insensitive, and a
    // camelCase argument ('projectKey') against a lowercased readout
    // ('projectkey') read as missing forever - the ALTER then ran on every
    // launch and failed as a duplicate on any store that already had it.
    final wanted = column.toLowerCase();
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    final has = rows.any((r) => '${r['name']}'.toLowerCase() == wanted);
    if (has) return;
    await db.execute(alter);
  }

  static Future<void> _create(DatabaseExecutor db) async {
    await db.execute('''
CREATE TABLE IF NOT EXISTS builds(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 projectName TEXT NOT NULL,
 instruction TEXT NOT NULL,
 intentJson TEXT NOT NULL,
 target TEXT NOT NULL,
 success INTEGER NOT NULL DEFAULT 1,
 status TEXT NOT NULL DEFAULT 'verified',
 error TEXT,
 fix TEXT,
 createdAt TEXT NOT NULL,
 projectKey TEXT NOT NULL DEFAULT '',
 parentVersion INTEGER
)''');
    await db.execute('''
CREATE TABLE IF NOT EXISTS rules(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 ruleText TEXT NOT NULL,
 targets TEXT NOT NULL DEFAULT 'all',
 hits INTEGER NOT NULL DEFAULT 0,
 misses INTEGER NOT NULL DEFAULT 0
)''');
    await db.execute('''
CREATE TABLE IF NOT EXISTS prefs(
 k TEXT PRIMARY KEY,
 v TEXT NOT NULL
)''');
    await db.execute('''
CREATE TABLE IF NOT EXISTS attempts(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 buildId INTEGER,
 projectName TEXT NOT NULL,
 instruction TEXT NOT NULL,
 intentJson TEXT NOT NULL,
 target TEXT NOT NULL,
 status TEXT NOT NULL DEFAULT 'planned',
 failureKind TEXT,
 failureDetail TEXT,
 evidenceJson TEXT,
 correction TEXT,
 createdAt TEXT NOT NULL,
 updatedAt TEXT NOT NULL
)''');
    await db.execute(_chatTableSql);
    await _createPlanCheckpoints(db);
    await db.execute(_conversationsTableSql);
    await db.execute(_changesTableSql);
    await db.execute(_changesIndexSql);
    await db.execute(_phrasingTableSql);
    await db.execute(_learnedAnswerTableSql);
    await db.execute(_learnedAnswerIndexSql);
    await db.execute(_envProfileTableSql);
    await db.execute(_clarificationAnswerTableSql);
    await db.execute(_openQuestionTableSql);
    await db.execute(_knowledgeConceptTableSql);
    await db.execute(_knowledgeConceptIndexSql);
    // A fresh store gets the same indexes the version-14 migration adds to an
    // existing one.
    await _createHotIndexes(db);
    await UnifiedKnowledgeStore.ensureFts5(db);
  }

  /// Attachments are paths on disk, not blobs: screenshots are hundreds of
  /// KB each and keeping them out of SQLite keeps reads fast.
  static const _chatTableSql = '''
CREATE TABLE IF NOT EXISTS chat(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 conversation TEXT NOT NULL DEFAULT 'default',
 role TEXT NOT NULL,
 text TEXT NOT NULL DEFAULT '',
 imagesJson TEXT NOT NULL DEFAULT '[]',
 actionsJson TEXT NOT NULL DEFAULT '[]',
 executedJson TEXT NOT NULL DEFAULT '[]',
 createdAt TEXT NOT NULL,
 source TEXT NOT NULL DEFAULT ''
)''';

  /// One row per conversation. The chat table holds the transcript; this
  /// holds what the transcript cannot answer: what the chat is called, which
  /// network it is about, its compacted summary and its structured state.
  ///
  /// The title is stored rather than always derived from the first message so
  /// a generated title and a manual rename both survive, and the summary is
  /// stored rather than recomputed so "summarize the summary" never happens.
  static const _conversationsTableSql = '''
CREATE TABLE IF NOT EXISTS conversations(
 id TEXT PRIMARY KEY,
 title TEXT NOT NULL DEFAULT '',
 project TEXT NOT NULL DEFAULT '',
 createdAt TEXT NOT NULL,
 updatedAt TEXT NOT NULL,
 summary TEXT NOT NULL DEFAULT '',
 summaryUpToId INTEGER NOT NULL DEFAULT 0,
 stateJson TEXT NOT NULL DEFAULT '{}'
)''';

  /// The exact, structured record of every network change the app made.
  ///
  /// This is what makes "undo that" reliable: the app looks up the last
  /// change for a conversation (or for a named device) instead of asking a
  /// model to remember which value it typed. One row = one field on one
  /// interface, with both values recorded verbatim.
  static const _changesTableSql = '''
CREATE TABLE IF NOT EXISTS changes(
 actionId INTEGER PRIMARY KEY AUTOINCREMENT,
 conversation TEXT NOT NULL,
 device TEXT NOT NULL,
 interface TEXT NOT NULL DEFAULT '',
 field TEXT NOT NULL,
 oldValue TEXT NOT NULL DEFAULT '',
 newValue TEXT NOT NULL DEFAULT '',
 source TEXT NOT NULL DEFAULT '',
 createdAt TEXT NOT NULL,
 undoneAt TEXT
)''';

  static const _changesIndexSql =
      'CREATE INDEX IF NOT EXISTS idx_changes_conversation '
      'ON changes(conversation, actionId DESC)';

  /// One concept entry per row: the THING the knowledge is about (see
  /// [ConceptKnowledge]), the explanation learned for it, optional
  /// summary/beginner/example variants, and the provenance + verification
  /// status that keep the replay honest. Separate from `learned_answer`,
  /// which stays the verbatim exact-question tier.
  static const _knowledgeConceptTableSql = '''
CREATE TABLE IF NOT EXISTS knowledge_concept(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 concept TEXT NOT NULL,
 label TEXT NOT NULL DEFAULT '',
 category TEXT NOT NULL DEFAULT '',
 answer TEXT NOT NULL,
 summary TEXT NOT NULL DEFAULT '',
 beginner TEXT NOT NULL DEFAULT '',
 example TEXT NOT NULL DEFAULT '',
 source TEXT NOT NULL DEFAULT '',
 origin TEXT NOT NULL DEFAULT 'provider',
 status TEXT NOT NULL DEFAULT 'unverified',
 qkey TEXT NOT NULL DEFAULT '',
 seenCount INTEGER NOT NULL DEFAULT 1,
 createdAt TEXT NOT NULL,
 updatedAt TEXT NOT NULL
)''';

  static const _knowledgeConceptIndexSql =
      'CREATE INDEX IF NOT EXISTS idx_knowledge_concept_concept '
      'ON knowledge_concept(concept)';

  /// Indexes for the queries the app runs on every screen.
  ///
  /// Loading a transcript is `WHERE conversation = ? ORDER BY id`, the saved
  /// network list is `WHERE projectName = ? ORDER BY createdAt`, and the
  /// failure view filters by project. Without these, SQLite scans the table
  /// and sorts the result on every open.
  ///
  /// The table name and the columns each index needs ride along because a
  /// migration has to survive a store that is missing one: the version
  /// counter is not proof the table or its newer columns landed, and an index
  /// statement that assumes them turns a recoverable store into an
  /// unopenable one.
  static const _hotIndexes = <(String, List<String>, String)>[
    (
      'chat',
      ['conversation', 'id'],
      'CREATE INDEX IF NOT EXISTS idx_chat_conversation_id '
          'ON chat(conversation, id)',
    ),
    (
      'builds',
      ['projectName', 'createdAt'],
      'CREATE INDEX IF NOT EXISTS idx_builds_project_created '
          'ON builds(projectName, createdAt)',
    ),
    (
      'attempts',
      ['projectName'],
      'CREATE INDEX IF NOT EXISTS idx_attempts_project '
          'ON attempts(projectName)',
    ),
    (
      'attempts',
      ['buildId'],
      'CREATE INDEX IF NOT EXISTS idx_attempts_build '
          'ON attempts(buildId)',
    ),
    (
      'clarification_answer',
      ['question_id', 'id'],
      'CREATE INDEX IF NOT EXISTS idx_clarification_question '
          'ON clarification_answer(question_id, id)',
    ),
  ];

  /// Create the hot-query indexes for whichever of those tables exist AND
  /// carry every column the index names.
  ///
  /// A legacy `builds` table can exist without `projectName` (the schema-10
  /// upgrade fixture is exactly that shape); creating the index there failed
  /// the whole open with "no such column", which is the unrecoverable-store
  /// failure the table check above was written to prevent.
  static Future<void> _createHotIndexes(DatabaseExecutor db) async {
    for (final (table, columns, sql) in _hotIndexes) {
      final present = await db.rawQuery(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
        [table],
      );
      if (present.isEmpty) continue;
      final info = await db.rawQuery('PRAGMA table_info($table)');
      final actual = {
        for (final row in info) '${row['name'] ?? ''}'.toLowerCase(),
      };
      if (!columns.every((column) => actual.contains(column.toLowerCase()))) {
        continue;
      }
      await db.execute(sql);
    }
  }

  /// One learned phrasing per row: what the user said, and the resolved
  /// brief it replayed to. Its own table, not prefs - a lesson is memory the
  /// app acts on, not a setting the user chose.
  static const _phrasingTableSql = '''
CREATE TABLE IF NOT EXISTS phrasing(
 phrasing TEXT PRIMARY KEY,
 rewrite TEXT NOT NULL,
 createdAt TEXT NOT NULL
)''';

  static const _learnedAnswerTableSql = '''
CREATE TABLE IF NOT EXISTS learned_answer(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 qkey TEXT NOT NULL,
 question TEXT NOT NULL,
 answer TEXT NOT NULL,
 source TEXT NOT NULL DEFAULT '',
 seenCount INTEGER NOT NULL DEFAULT 1,
 confirmed INTEGER NOT NULL DEFAULT 0,
 createdAt TEXT NOT NULL,
 lastSeenAt TEXT NOT NULL
)''';

  static const _learnedAnswerIndexSql =
      'CREATE INDEX IF NOT EXISTS idx_learned_answer_qkey '
      'ON learned_answer(qkey)';

  /// One row per DISTINCT question the offline material could not answer.
  /// The question text is the key (normalized), so the same ask asked twice
  /// is one row with a bigger hit count - the ranking a corpus backlog needs.
  /// Deliberately NOT in the backup export: it is a local to-do, not memory
  /// the user is asked to reproduce on another machine.
  static const _openQuestionTableSql = '''
CREATE TABLE IF NOT EXISTS open_question(
 question TEXT PRIMARY KEY,
 hits INTEGER NOT NULL DEFAULT 1,
 firstSeenAt TEXT NOT NULL,
 lastSeenAt TEXT NOT NULL
)''';

  /// How many distinct open questions the backlog keeps. Beyond this, the
  /// least-recently-asked rows fall off: a backlog that grows forever is a
  /// list nobody reads, and the newest misses are the live ones.
  static const int openQuestionCap = 200;

  /// Record a question the offline material could not answer.
  ///
  /// The text is normalized for the key (case and whitespace collapsed) so
  /// "What is VTP?" and "what is vtp" rank as one miss; the FIRST spelling
  /// is what the screen shows. A learning hiccup must never cost the turn
  /// its answer - callers wrap this in try/catch and so does the SQL.
  Future<void> recordOpenQuestion(String question) async {
    final db = _active;
    if (db == null) return;
    final raw = question.trim();
    if (raw.isEmpty) return;
    final key = _openQuestionKey(raw);
    final now = DateTime.now().toIso8601String();
    try {
      await db.transaction((txn) async {
        final existing = await txn.query(
          'open_question',
          where: 'question=?',
          whereArgs: [key],
          limit: 1,
        );
        if (existing.isEmpty) {
          await txn.insert('open_question', {
            'question': key,
            'hits': 1,
            'firstSeenAt': now,
            'lastSeenAt': now,
          });
        } else {
          await txn.update(
            'open_question',
            {
              'hits': (existing.first['hits'] as int? ?? 1) + 1,
              'lastSeenAt': now,
            },
            where: 'question=?',
            whereArgs: [key],
          );
        }
        // Enforce the cap inside the same transaction: the newest misses
        // stay, the stale ones fall off.
        final stale = await txn.query(
          'open_question',
          columns: ['lastSeenAt'],
          orderBy: 'lastSeenAt DESC',
          offset: openQuestionCap,
          limit: 1,
        );
        if (stale.isNotEmpty) {
          await txn.delete(
            'open_question',
            where: 'lastSeenAt<=?',
            whereArgs: [stale.first['lastSeenAt']],
          );
        }
      });
      notifyListeners();
    } catch (_) {
      // A backlog row is never worth a crash.
    }
  }

  /// The distinct questions the offline material could not answer, most
  /// recently asked first, with their hit counts.
  Future<List<({String question, int hits, String lastSeenAt})>> openQuestions({
    int limit = 50,
  }) async {
    final db = _active;
    if (db == null) return const [];
    try {
      final rows = await db.query(
        'open_question',
        orderBy: 'lastSeenAt DESC',
        limit: limit,
      );
      return [
        for (final row in rows)
          (
            question: '${row['question'] ?? ''}',
            hits: (row['hits'] as num?)?.toInt() ?? 1,
            lastSeenAt: '${row['lastSeenAt'] ?? ''}',
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Clear the whole backlog. The screen is the only caller: the list is
  /// the user's to-do, so the user owns deleting it.
  Future<void> clearOpenQuestions() async {
    final db = _active;
    if (db == null) return;
    try {
      await db.delete('open_question');
      notifyListeners();
    } catch (_) {}
  }

  /// The user answered a question the offline material missed.
  ///
  /// This closes the learning loop in one write: the answer is kept for the
  /// exact question (the replay tier), filed under [topic] as user-taught
  /// concept knowledge (so a paraphrase reaches it), and the question leaves
  /// the learning queue. User-written answers are knowledge the app is
  /// entitled to keep, so the entry starts confirmed and the provenance line
  /// says "you taught me". Nothing here leaves the device.
  Future<void> teachOpenQuestion({
    required String question,
    required String topic,
    required String answer,
  }) async {
    final db = _active;
    if (db == null) return;
    final rawQuestion = question.trim();
    final cleanAnswer = answer.trim();
    if (rawQuestion.isEmpty || cleanAnswer.isEmpty) return;
    final requestedName = topic.trim().isEmpty ? rawQuestion : topic.trim();
    // A topic that names a curated concept exactly is filed under that
    // concept, so the alias table and paraphrases reach it; a free-form
    // topic keeps the user's own name.
    final name = ConceptKnowledge.canonicalName(requestedName) ?? requestedName;
    // Both tiers redact exactly as every other write does, so a pasted
    // credential can never become replayable knowledge.
    final safeQuestion = NetworkIntent.redactSecrets(rawQuestion);
    final safeAnswer = NetworkIntent.redactSecrets(cleanAnswer);
    final key = LearnedAnswers.keyFor(safeQuestion);
    final now = DateTime.now().toIso8601String();
    int? learnedId;
    try {
      int? pendingId;
      await db.transaction((txn) async {
        final existing = await txn.query(
          'learned_answer',
          where: 'qkey = ?',
          whereArgs: [key],
          limit: 1,
        );
        if (existing.isEmpty) {
          pendingId = await txn.insert('learned_answer', {
            'qkey': key,
            'question': safeQuestion,
            'answer': safeAnswer,
            'source': 'you taught me',
            'seenCount': 1,
            'confirmed': 1,
            'createdAt': now,
            'lastSeenAt': now,
          });
        } else {
          pendingId = (existing.first['id'] as num?)?.toInt();
          await txn.update(
            'learned_answer',
            {
              'question': safeQuestion,
              'answer': safeAnswer,
              'source': 'you taught me',
              // The user's answer is the authority for this question; it is
              // confirmed rather than left waiting for a second sighting.
              'seenCount': 1,
              'confirmed': 1,
              'lastSeenAt': now,
            },
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
        }
        await txn.delete(
          'open_question',
          where: 'question = ?',
          whereArgs: [_openQuestionKey(rawQuestion)],
        );
      });
      // Only a committed transaction earns an index sync: a rolled-back
      // insert's id must not be indexed.
      learnedId = pendingId;
    } catch (_) {
      // A store hiccup must not lose the lesson silently: the concept write
      // below still runs, and the caller reports the refreshed state.
    }
    // saveConcept re-indexes its concept row itself (see [_upsertConcept]);
    // this tier only owes the learned row above.
    await saveConcept(concept: name, label: requestedName, answer: safeAnswer);
    if (learnedId != null) await _syncLearnedDoc(learnedId);
    notifyListeners();
  }

  /// Keep one scoped web lookup as knowledge.
  ///
  /// The result is unverified (a web page is a source, not a proof), carries
  /// its source and URL, and is stored in both offline tiers: the exact
  /// question replays it, and the topic lets a paraphrase reach it. An
  /// existing answer for the same question is never overwritten - a user or
  /// model answer outranks a web excerpt.
  Future<void> saveLookupAnswer({
    required String question,
    required String topic,
    required String answer,
    required String source,
    required String sourceUrl,
  }) async {
    final db = _active;
    if (db == null) return;
    final rawQuestion = question.trim();
    final cleanAnswer = answer.trim();
    if (rawQuestion.isEmpty || cleanAnswer.isEmpty) return;
    final safeQuestion = NetworkIntent.redactSecrets(rawQuestion);
    final safeAnswer = NetworkIntent.redactSecrets(cleanAnswer);
    final key = LearnedAnswers.keyFor(safeQuestion);
    final now = DateTime.now().toIso8601String();
    int? learnedId;
    try {
      int? pendingId;
      await db.transaction((txn) async {
        final existing = await txn.query(
          'learned_answer',
          where: 'qkey = ?',
          whereArgs: [key],
          limit: 1,
        );
        if (existing.isEmpty) {
          pendingId = await txn.insert('learned_answer', {
            'qkey': key,
            'question': safeQuestion,
            'answer': safeAnswer,
            'source': source,
            'seenCount': 1,
            'confirmed': 0,
            'createdAt': now,
            'lastSeenAt': now,
          });
        }
        await txn.delete(
          'open_question',
          where: 'question = ?',
          whereArgs: [_openQuestionKey(rawQuestion)],
        );
      });
      learnedId = pendingId;
    } catch (_) {
      // Knowledge capture never breaks the turn that produced it.
    }
    final requested = topic.trim().isEmpty ? safeQuestion : topic.trim();
    final name =
        ConceptKnowledge.canonicalName(requested) ?? requested.toLowerCase();
    await _upsertConcept(
      concept: name,
      label: requested,
      answer: safeAnswer,
      source: sourceUrl.trim().isEmpty ? source : '$source - $sourceUrl',
      origin: 'web',
      qkey: key,
      confirmed: false,
    );
    // [_upsertConcept] already re-indexed the concept row; only a learned
    // row inserted above (an existing answer is never overwritten) is owed
    // an index sync here.
    if (learnedId != null) await _syncLearnedDoc(learnedId);
    notifyListeners();
  }

  /// Drop one question from the learning queue without teaching it. Used
  /// when the user decides the question is not worth keeping - the list is
  /// their to-do, not a debt.
  Future<void> dismissOpenQuestion(String question) async {
    final db = _active;
    if (db == null) return;
    final raw = question.trim();
    if (raw.isEmpty) return;
    try {
      await db.delete(
        'open_question',
        where: 'question = ?',
        whereArgs: [_openQuestionKey(raw)],
      );
      notifyListeners();
    } catch (_) {}
  }

  /// The dedupe key for an open question: case and whitespace collapsed,
  /// trailing punctuation stripped - the same ask typed as a question and
  /// as a sentence is one miss, not two.
  static String _openQuestionKey(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[?!.]+$'), '')
      .trim();

  /// The remembered environment (see [EnvironmentProfile]): exactly one row,
  /// because "the user's environment" is one fact, not a history - the newest
  /// merge replaces the row, and the JSON carries its own timestamp.
  static const _envProfileTableSql = '''
CREATE TABLE IF NOT EXISTS environment_profile(
 id INTEGER PRIMARY KEY CHECK(id = 1),
 json TEXT NOT NULL,
 updatedAt TEXT NOT NULL
)''';

  /// Answers to clarifying questions (see [ClarificationService]): "OSPF or
  /// static?" -> "OSPF", remembered WITH the venue/scale it was answered
  /// under, so a home-lab answer never silently becomes the office answer.
  /// A row with no venue applies anywhere - the user said it without a site
  /// in play.
  static const _clarificationAnswerTableSql = '''
CREATE TABLE IF NOT EXISTS clarification_answer(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 question_id TEXT NOT NULL,
 answer TEXT NOT NULL,
 venue TEXT NOT NULL DEFAULT '',
 scale INTEGER NOT NULL DEFAULT 0,
 created_at TEXT NOT NULL
)''';

  /// Used by unit tests to create schema on an in-memory db.
  static Future<void> createSchema(DatabaseExecutor db) async {
    await _create(db);
    await _createStoreMeta(db);
  }

  /// The store's own bookkeeping, one row per key. Nothing here is user
  /// content: it is not exported, not restored and not shown on any screen.
  /// Created on every open as well as on creation, so a store that predates
  /// it gains the table at the next launch without a schema-version bump.
  static Future<void> _createStoreMeta(DatabaseExecutor db) async {
    await db.execute('''
CREATE TABLE IF NOT EXISTS store_meta(
 key TEXT PRIMARY KEY,
 value TEXT NOT NULL
)''');
  }

  @visibleForTesting
  static Future<Database> openStoreForTest(String path) => _openStore(path);

  /// Used by unit tests to take a store from [oldVersion] to the current
  /// schema, so the migration chain is testable against a real file.
  static Future<void> upgradeSchema(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) => _upgrade(db, oldVersion, newVersion);

  Future<int> logBuild(BuildRecord r) async {
    final id = await _active!.insert(
      'builds',
      await _storedRow(r.projectName, r.toMap()),
    );
    notifyListeners();
    return id;
  }

  Future<BuildRecord?> latestBuildNamed(String name) async {
    final db = _active;
    if (db == null) return null;
    final rows = await db.query(
      'builds',
      where: 'projectName=?',
      whereArgs: [name],
      orderBy: 'createdAt DESC, id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : BuildRecord.fromMap(rows.single);
  }

  /// Import one project and its local companion data as one indivisible save.
  Future<int> saveProjectWithPrefs(
    BuildRecord record,
    Map<String, String> prefs,
  ) async {
    final db = _active;
    if (db == null) throw StateError('Local history is unavailable.');
    final safeRow = StoredPrivacy.row(record.toMap());
    final id = await db.transaction((txn) async {
      final id = await txn.insert('builds', safeRow);
      for (final entry in prefs.entries) {
        await txn.insert('prefs', {
          'k': entry.key,
          'v': StoredPrivacy.redact(entry.value),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      return id;
    });
    notifyListeners();
    return id;
  }

  /// Save a layout choice onto the plan that is still awaiting its first
  /// build. The matching planned attempt is updated in the same transaction,
  /// so reopening history does not fall back to the unreviewed drawing.
  Future<bool> updatePlannedBuildIntent({
    required int id,
    required NetworkIntent intent,
  }) async {
    final db = _active;
    if (db == null) return false;
    final intentJson = jsonEncode(intent.toJson(includeSecrets: false));
    final updated = await db.transaction<bool>((txn) async {
      final count = await txn.update(
        'builds',
        StoredPrivacy.row({'intentJson': intentJson}),
        where: 'id=? AND status=?',
        whereArgs: [id, 'planned'],
      );
      if (count == 0) return false;
      await txn.update(
        'attempts',
        StoredPrivacy.row({'intentJson': intentJson}),
        where: 'buildId=? AND status=?',
        whereArgs: [id, 'planned'],
      );
      return true;
    });
    if (updated) notifyListeners();
    return updated;
  }

  Future<void> updateBuildOutcome({
    required int id,
    required bool success,
    required String status,
    String? error,
    String? fix,
  }) async {
    final values = <String, dynamic>{
      'success': success ? 1 : 0,
      'status': status,
      'error': error,
    };
    if (fix != null) values['fix'] = fix;
    await _active!.update(
      'builds',
      StoredPrivacy.row(values),
      where: 'id=?',
      whereArgs: [id],
    );
    notifyListeners();
    // THE REPAIR LOOP CLOSES HERE. This is the one choke point every build
    // path reports through (PT autopilot evidence, GNS3 push, the offline
    // .pkt write), so it is also the only place worth teaching from: a rule
    // the repair pass proposed is promoted only when the plan it was found in
    // actually built, and is dropped when that build failed. Learning must
    // never be wired to "a repair ran" - that would teach the app to repeat
    // fixes that do not survive a build.
    try {
      final plan = await planForBuild(id);
      if (plan != null) {
        await confirmRepairedPlan(
          plan,
          verified: success && status == 'verified',
        );
      }
    } catch (_) {
      // A learning hiccup must never cost a build its outcome.
    }
  }

  /// The plan a build row was written for, or null when it cannot be read
  /// back. Used to match a build against the repair that shaped it.
  Future<NetworkIntent?> planForBuild(int id) async {
    final db = _active;
    if (db == null) return null;
    final rows = await db.query(
      'builds',
      columns: ['intentJson'],
      where: 'id=?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    try {
      final raw = rows.first['intentJson']?.toString() ?? '';
      if (raw.isEmpty) return null;
      return NetworkIntent.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  // --- repair learning ---------------------------------------------------
  // The repair pass finds real defects in a real plan. When the plan it
  // produced BUILDS, the defect is worth teaching. Until then the candidate
  // rules are parked under the plan's fingerprint with no effect at all.

  /// prefs key holding the parked, not-yet-proven repair rules.
  static const repairLearningKey = 'repair_learning';

  /// Park the rules a repair pass would like to teach, keyed by the shape of
  /// the plan it repaired.
  ///
  /// Parking teaches nothing. The rules are promoted by [confirmRepairedPlan]
  /// once a build of this exact plan comes back verified, and are dropped when
  /// it fails. Nothing here is visible to a planner in the meantime.
  Future<void> noteRepairedPlan({
    required NetworkIntent plan,
    required List<RepairFix> fixes,
    required String target,
  }) async {
    final db = _active;
    if (db == null) return;
    final rules = RepairLearning.rulesFrom(fixes);
    if (rules.isEmpty) return;
    final fp = RepairLearning.fingerprint(plan);
    final parked = await _repairCandidates();
    // One entry per plan shape: a second repair of the same plan replaces the
    // first, rather than stacking two copies of the same lesson.
    final kept = <Map<String, dynamic>>[
      {
        'fp': fp,
        'target': target.trim().isEmpty ? 'all' : target.trim(),
        'rules': rules,
        'at': DateTime.now().toIso8601String(),
      },
      for (final entry in parked)
        if (entry['fp'] != fp) entry,
    ].take(RepairLearning.maxCandidates).toList();
    await setPref(repairLearningKey, jsonEncode(kept));
  }

  /// Resolve what a build of [plan] means for the rules a repair parked.
  ///
  /// Verified promotes them into [rules] (scoped to the target the plan was
  /// repaired for, and skipped when the app already knows the rule); anything
  /// else discards them. Returns how many rules were promoted, so callers and
  /// tests can see the promotion actually happened.
  ///
  /// Nothing negative is ever recorded. A failed build teaches the app what
  /// NOT to do, and storing that is how a store starts steering plans away
  /// from a fix that was merely unlucky; the failing build is already in
  /// [recentBuilds] for anything that needs the evidence.
  Future<int> confirmRepairedPlan(
    NetworkIntent plan, {
    required bool verified,
  }) async {
    final db = _active;
    if (db == null) return 0;
    final fp = RepairLearning.fingerprint(plan);
    final parked = await _repairCandidates();
    final match = parked.where((e) => e['fp'] == fp).toList();
    if (match.isEmpty) return 0;
    final rest = parked.where((e) => e['fp'] != fp).toList();
    if (!verified) {
      await setPref(repairLearningKey, jsonEncode(rest));
      return 0;
    }
    var promoted = 0;
    for (final entry in match) {
      final known = {
        for (final rule in await allRules()) rule.ruleText.trim().toLowerCase(),
      };
      for (final rule in (entry['rules'] as List?) ?? const []) {
        final text = rule.toString().trim();
        if (text.isEmpty || known.contains(text.toLowerCase())) continue;
        known.add(text.toLowerCase());
        await addRule(text, targets: entry['target']?.toString() ?? 'all');
        promoted++;
      }
    }
    await setPref(repairLearningKey, jsonEncode(rest));
    return promoted;
  }

  /// The parked repair candidates, newest first. Unparseable content is
  /// treated as empty: a corrupt pref must not stop the app.
  Future<List<Map<String, dynamic>>> _repairCandidates() async {
    final db = _active;
    if (db == null) return const [];
    final rows = await db.query(
      'prefs',
      columns: ['v'],
      where: 'k=?',
      whereArgs: [repairLearningKey],
      limit: 1,
    );
    if (rows.isEmpty) return const [];
    try {
      final decoded = jsonDecode(rows.first['v']?.toString() ?? '[]');
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<int> logAttempt(BuildAttempt attempt) async {
    final id = await _active!.insert(
      'attempts',
      await _storedRow(attempt.projectName, attempt.toMap()),
    );
    notifyListeners();
    return id;
  }

  Future<void> updateAttempt({
    required int id,
    required String status,
    String? failureKind,
    String? failureDetail,
    String? evidenceJson,
    String? correction,
  }) async {
    await _active!.update(
      'attempts',
      StoredPrivacy.row({
        'status': status,
        'failureKind': failureKind,
        'failureDetail': failureDetail,
        'evidenceJson': evidenceJson,
        'correction': correction,
        'updatedAt': DateTime.now().toIso8601String(),
      }),
      where: 'id=?',
      whereArgs: [id],
    );
    notifyListeners();
  }

  Future<BuildAttempt?> latestAttemptForBuild(int buildId) async {
    final rows = await _active!.query(
      'attempts',
      where: 'buildId=?',
      whereArgs: [buildId],
      orderBy: 'id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : BuildAttempt.fromMap(rows.first);
  }

  Future<List<BuildAttempt>> recentAttempts({int limit = 30}) async {
    final db = _active;
    if (db == null) return const [];
    final rows = await db.query('attempts', orderBy: 'id DESC', limit: limit);
    return rows.map(BuildAttempt.fromMap).toList();
  }

  static const _archivePrefix = 'project.archive.v1:';

  // Only identity metadata. No plans, credentials, checks or artifacts
  // need to be read or rewritten when marking an archive.
  Future<List<BuildRecord>> projectArchiveHeaders() async {
    final db = _active;
    if (db == null) return [];
    final rows = await db.query(
      'builds',
      columns: ['id', 'projectName', 'projectKey', 'parentVersion'],
      orderBy: 'id DESC',
    );
    return [
      for (final row in rows)
        BuildRecord(
          id: row['id'] as int,
          projectName: row['projectName'] as String,
          projectKey: row['projectKey'] as String? ?? '',
          parentVersionId: row['parentVersion'] as int?,
          instruction: '',
          intentJson: '{}',
          target: '',
          createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        ),
    ];
  }

  Future<Set<String>> projectArchiveScopes() async {
    final db = _active;
    if (db == null) return {};
    final rows = await db.query(
      'prefs',
      columns: ['k'],
      where: 'k LIKE ?',
      whereArgs: ['$_archivePrefix%'],
    );
    return {
      for (final row in rows)
        (row['k'] as String).substring(_archivePrefix.length),
    };
  }

  Future<void> setProjectArchiveScope(String scope, bool archived) async {
    final db = _active;
    if (db == null) throw StateError('Local history is unavailable.');
    if (!RegExp(
      r'^(build-row:[0-9]+|project:[a-zA-Z0-9:-]+)$',
    ).hasMatch(scope)) {
      throw ArgumentError('Invalid project archive scope.');
    }
    final key = '$_archivePrefix$scope';
    if (archived) {
      await db.insert('prefs', {
        'k': key,
        'v': 'archived',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } else {
      await db.delete('prefs', where: 'k=?', whereArgs: [key]);
    }
    notifyListeners();
  }

  Future<List<BuildRecord>> recentBuilds({
    int limit = 20,
    Set<int> skipIds = const {},
  }) async {
    final db = _active;
    if (db == null) return const [];
    if (skipIds.isEmpty) {
      final rows = await db.query('builds', orderBy: 'id DESC', limit: limit);
      return rows.map(BuildRecord.fromMap).toList();
    }
    if (limit <= 0) return [];
    final kept = <BuildRecord>[];
    int? after;
    while (kept.length < limit) {
      final rows = await db.query(
        'builds',
        where: after == null ? null : 'id < ?',
        whereArgs: after == null ? null : [after],
        orderBy: 'id DESC',
        limit: limit,
      );
      if (rows.isEmpty) break;
      for (final row in rows) {
        if (!skipIds.contains(row['id'])) kept.add(BuildRecord.fromMap(row));
      }
      after = rows.last['id'] as int;
    }
    return kept.take(limit).toList();
  }

  Future<List<BuildRecord>> projectVersions(String key) async {
    final db = _active;
    if (db == null) return const [];
    final rows = await db.query(
      'builds',
      where:
          'projectKey = ? OR ((projectKey IS NULL OR projectKey = ?) AND projectName = ?)',
      whereArgs: [key, '', key],
      orderBy: 'createdAt ASC, id ASC',
    );
    return rows.map(BuildRecord.fromMap).toList();
  }

  /// Naive keyword search for similar past builds (offline, no vectors v1).
  Future<List<BuildRecord>> searchSimilar(
    String instruction, {
    int limit = 5,
  }) async {
    final words = instruction
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 3)
        .take(6)
        .toList();
    if (words.isEmpty) return recentBuilds(limit: limit);
    final where = words.map((_) => 'lower(instruction) LIKE ?').join(' OR ');
    final args = words.map((w) => '%$w%').toList();
    final rows = await _active!.query(
      'builds',
      where: where,
      whereArgs: args,
      orderBy: 'id DESC',
      limit: limit,
    );
    if (rows.isEmpty) return recentBuilds(limit: limit);
    return rows.map(BuildRecord.fromMap).toList();
  }

  Future<int> addRule(String text, {String targets = 'all'}) async {
    final id = await _active!.insert(
      'rules',
      await _storedRow(
        'default',
        LearnedRule(ruleText: text, targets: targets).toMap(),
      ),
    );
    notifyListeners();
    return id;
  }

  Future<List<LearnedRule>> allRules() async {
    final db = _active;
    if (db == null) return const [];
    final rows = await db.query('rules', orderBy: 'id DESC', limit: 100);
    return rows.map(LearnedRule.fromMap).toList();
  }

  /// Only the rules a user actually taught the app.
  ///
  /// The Memory screen also files the sidecar's journal advice (the
  /// `/suggest` suggestion strings) as rules with an `autopilot` target.
  /// That text is troubleshooting prose, not a rule - feeding it to the
  /// planner's rule reader meant one sentence that merely *mentions* OSPF
  /// silently rewrote every later keyless plan. Journal rows stay in
  /// [allRules] so they remain reviewable and deletable, but planners and
  /// model context must read rules through this method instead.
  static bool _isPlannerRule(LearnedRule rule) {
    final targets = rule.targets
        .toLowerCase()
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty);
    if (targets.contains('autopilot')) return false;
    return _isInstructionLike(rule.ruleText);
  }

  /// A rule steers every future plan, so only instruction-shaped text
  /// qualifies. Pasted diagnostics - a failure report, a preflight dump, a
  /// definitions paragraph - were saved as rules with target `all`, and one
  /// of them ("...base 2-device topology...") set every later brief's scale
  /// to 2. An instruction is short, plain and directive; a report is long,
  /// markdown-heavy or self-describing as a failure.
  static bool _isInstructionLike(String text) {
    final t = text.trim();
    if (t.isEmpty || t.length > 200) return false;
    if (RegExp(r'\*\*|^\s*[-*]\s|^\s*\d+\.\s|`').hasMatch(t)) return false;
    if (RegExp(
      r'\bunrecovered\b|\brecurr(?:ing|ed)\b|\bpreflight\b|\bstack trace\b'
      r'|\bmismatch\b|\bdebug\b|\bledger\b|\bmissing\b'
      r'|\bfail(?:ed|ure)s?\b',
      caseSensitive: false,
    ).hasMatch(t)) {
      return false;
    }
    return true;
  }

  /// Rule texts safe to steer a plan or a model prompt: user-taught rules
  /// only. Journal advice is excluded, including legacy rows written before
  /// the targets were recorded.
  Future<List<String>> plannerRuleTexts() async => [
    for (final rule in await allRules())
      if (_isPlannerRule(rule)) rule.ruleText,
  ];

  Future<void> markRule(int id, bool helpful) async {
    await _active!.rawUpdate(
      helpful
          ? 'UPDATE rules SET hits=hits+1 WHERE id=?'
          : 'UPDATE rules SET misses=misses+1 WHERE id=?',
      [id],
    );
    notifyListeners();
  }

  Future<void> setPref(String k, String v) async {
    await _protectText('default', v);
    await _protectStructuredSecrets('default', v);
    await _active!.insert('prefs', {
      'k': k,
      'v': StoredPrivacy.redact(v),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  Future<Map<String, String>> allPrefs() async {
    final db = _active;
    if (db == null) return const {};
    final rows = await db.query('prefs', limit: 200);
    return {for (final r in rows) (r['k'] as String): (r['v'] as String)};
  }

  Future<String?> readPref(String key) async {
    final db = _active;
    if (db == null) return null;
    final rows = await db.query(
      'prefs',
      columns: ['v'],
      where: 'k=?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['v'] as String?;
  }

  // --- environment profile -------------------------------------------------

  /// The remembered environment (venue, scale, budget, skill), or null when
  /// nothing has been learned yet. A row whose JSON will not parse reads as
  /// "nothing learned" - the advisor then just answers from the message, as
  /// it always did, instead of the chat breaking over one bad value.
  Future<EnvironmentProfile?> environmentProfile() async {
    final db = _active;
    if (db == null) return null;
    final rows = await db.query(
      'environment_profile',
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return EnvironmentProfile.tryDecode('${rows.first['json'] ?? ''}');
  }

  /// Store the environment, replacing whatever was there: one row, newest
  /// merge wins.
  Future<void> setEnvironmentProfile(EnvironmentProfile profile) async {
    final db = _active;
    if (db == null) return;
    final now = DateTime.now().toIso8601String();
    final stamped = profile.updatedAt.isEmpty
        ? EnvironmentProfile(
            venue: profile.venue,
            scale: profile.scale,
            budget: profile.budget,
            skill: profile.skill,
            updatedAt: now,
            source: profile.source,
          )
        : profile;
    await db.insert('environment_profile', {
      'id': 1,
      'json': jsonEncode(StoredPrivacy.redact(stamped.toJson())),
      'updatedAt': stamped.updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  /// Forget the environment entirely. The advisor goes back to deriving
  /// everything from each message, which is the behaviour this store was
  /// added on top of - forgetting is always safe.
  Future<void> forgetEnvironmentProfile() async {
    final db = _active;
    if (db == null) return;
    await db.delete('environment_profile');
    notifyListeners();
  }

  // --- clarification answers ------------------------------------------------

  /// Remember one answered clarification (see [ClarificationService]).
  /// [venue]/[scale] stamp the environment it was answered under, so the
  /// lookup can prefer an answer given for the same kind of site.
  Future<void> rememberClarification(
    String questionId,
    String answer, {
    String venue = '',
    int scale = 0,
  }) async {
    final db = _active;
    if (db == null) return;
    await db.insert('clarification_answer', {
      'question_id': questionId,
      'answer': NetworkIntent.redactSecrets(answer),
      'venue': venue,
      'scale': scale,
      'created_at': DateTime.now().toIso8601String(),
    });
    notifyListeners();
  }

  /// Every remembered answer, newest first - what the Memory screen lists.
  Future<List<Map<String, dynamic>>> clarificationAnswers() async {
    final db = _active;
    if (db == null) return const [];
    return db.query('clarification_answer', orderBy: 'id DESC', limit: 200);
  }

  /// The remembered answer for [questionId], or null.
  ///
  /// Preference order: an answer given under the SAME venue (newest first),
  /// then a venue-less global answer. A home-lab answer must never silently
  /// become the office answer, but an answer given with no site in play
  /// applies everywhere. The scale stamp stays informational - it shows the
  /// Memory screen what the answer was given for.
  Future<String?> answerForClarification(
    String questionId,
    EnvironmentProfile? profile,
  ) async {
    final db = _active;
    if (db == null) return null;
    final rows = await db.query(
      'clarification_answer',
      where: 'question_id = ?',
      whereArgs: [questionId],
      orderBy: 'id DESC',
    );
    if (rows.isEmpty) return null;
    final venue = profile?.venue ?? '';
    Map<String, dynamic>? venueMatch;
    Map<String, dynamic>? globalMatch;
    for (final row in rows) {
      final rowVenue = '${row['venue'] ?? ''}';
      if (venue.isNotEmpty && rowVenue == venue) {
        venueMatch ??= row;
      } else if (rowVenue.isEmpty) {
        globalMatch ??= row;
      }
    }
    final picked = venueMatch ?? globalMatch;
    if (picked == null) return null;
    return '${picked['answer'] ?? ''}';
  }

  /// Forget one remembered answer.
  Future<void> forgetClarification(int id) async {
    final db = _active;
    if (db == null) return;
    await db.delete('clarification_answer', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  // --- phrasing memory ---------------------------------------------------

  /// Remember one phrasing lesson (see [PhrasingMemoryService]): the words
  /// the user used, and the resolved brief they meant. The live index is
  /// refreshed here, so the very next parse sees the lesson.
  ///
  /// [key] must already be canonical - hand it
  /// [PhrasingMemoryService.normalizeKey] (which is exactly what
  /// [PhrasingMemoryService.teachIfResolved] hands you), because lookup
  /// queries canonical keys.
  Future<void> teachPhrasing(String key, String rewrite) async {
    final db = _active;
    if (db == null) return;
    await db.insert('phrasing', {
      'phrasing': NetworkIntent.redactSecrets(key),
      'rewrite': NetworkIntent.redactSecrets(rewrite),
      'createdAt': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _refreshPhrasingIndex();
    notifyListeners();
  }

  /// Replace the live index from SQLite. Newest first, capped: the index is
  /// a replay cache, not an archive.
  Future<void> _refreshPhrasingIndex() async {
    final db = _active;
    if (db == null) return;
    final rows = await db.query(
      'phrasing',
      orderBy: 'createdAt DESC',
      limit: 100,
    );
    PhrasingMemoryService.setIndex([
      for (final r in rows)
        (phrasing: r['phrasing'].toString(), rewrite: r['rewrite'].toString()),
    ]);
  }

  /// Every learned phrasing, newest first - what the Memory screen lists.
  Future<List<Map<String, dynamic>>> allPhrasings() async {
    final db = _active;
    if (db == null) return const [];
    return db.query('phrasing', orderBy: 'createdAt DESC', limit: 100);
  }

  /// Drop one learned phrasing by its stored key.
  Future<void> forgetPhrasing(String key) async {
    final db = _active;
    if (db == null) return;
    await db.delete('phrasing', where: 'phrasing = ?', whereArgs: [key]);
    await _refreshPhrasingIndex();
    notifyListeners();
  }

  // --- misparse ledger (user corrections, counted) -------------------------

  /// The pref holding the ledger AND its turn counter. One blob, the way the
  /// repair candidates are stored, so the numerator and the denominator
  /// cannot drift apart.
  static const misparseLedgerKey = 'misparse_ledger';

  /// Read the raw ledger blob. Unparseable content is empty: a corrupt pref
  /// must not stop the app.
  Future<({List<MisparseEntry> entries, int turns})> _misparseState() async {
    final db = _active;
    if (db == null) return (entries: const <MisparseEntry>[], turns: 0);
    final rows = await db.query(
      'prefs',
      columns: ['v'],
      where: 'k=?',
      whereArgs: [misparseLedgerKey],
      limit: 1,
    );
    if (rows.isEmpty) return (entries: const <MisparseEntry>[], turns: 0);
    try {
      final decoded = jsonDecode(rows.first['v']?.toString() ?? '{}');
      if (decoded is! Map) return (entries: const <MisparseEntry>[], turns: 0);
      final raw = decoded['entries'];
      return (
        entries: [
          if (raw is List)
            for (final item in raw)
              if (item is Map)
                MisparseEntry.fromMap(Map<String, dynamic>.from(item)),
        ],
        turns: (decoded['turns'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return (entries: const <MisparseEntry>[], turns: 0);
    }
  }

  Future<void> _writeMisparseState(
    List<MisparseEntry> entries,
    int turns, {
    bool notify = true,
  }) async {
    final db = _active;
    if (db == null) return;
    await db.insert('prefs', {
      'k': misparseLedgerKey,
      'v': jsonEncode(
        StoredPrivacy.redact({
          'turns': turns,
          'entries': [for (final e in entries) e.toMap()],
        }),
      ),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (notify) notifyListeners();
  }

  /// One more turn the app parsed into a plan. The denominator of the
  /// misparse rate: without it, "improving" would be unmeasurable.
  Future<void> noteParsedTurn() async {
    final db = _active;
    if (db == null) return;
    final state = await _misparseState();
    // No notify: a counter is not something any widget renders on its own,
    // and rebuilding the world once per turn is a cost for no one.
    await _writeMisparseState(state.entries, state.turns + 1, notify: false);
  }

  /// Log one user correction. Returns the row after the merge - its [count]
  /// and [MisparseEntry.status] say whether this wording has been corrected
  /// enough times to be worth reviewing - or null when nothing was recorded
  /// (no store, or a correction that would not replay).
  Future<MisparseEntry?> recordMisparse({
    required String original,
    required String understood,
    required String corrected,
    required String slot,
    required String source,
  }) async {
    final db = _active;
    if (db == null) return null;
    final state = await _misparseState();
    final result = MisparseLedger.record(
      entries: state.entries,
      original: original,
      understood: understood,
      corrected: corrected,
      slot: slot,
      source: source,
    );
    await _writeMisparseState(result.entries, state.turns);
    return result.entry;
  }

  /// Every logged correction, newest first.
  Future<List<MisparseEntry>> misparseLedger() async =>
      (await _misparseState()).entries;

  /// The numbers the Memory health strip shows.
  ///
  /// [corrections] is every correction the user ever had to make;
  /// [turns] every turn parsed into a plan. The rate is corrections per
  /// parsed turn, so a falling number means the lessons are landing - it is
  /// counted, not felt.
  Future<
    ({int turns, int corrections, int proposed, int taught, int dismissed})
  >
  misparseStats() async {
    final state = await _misparseState();
    var corrections = 0;
    var proposed = 0;
    var taught = 0;
    var dismissed = 0;
    for (final e in state.entries) {
      corrections += e.count;
      switch (e.status) {
        case 'proposed':
          proposed++;
        case 'taught':
          taught++;
        case 'dismissed':
          dismissed++;
      }
    }
    return (
      turns: state.turns,
      corrections: corrections,
      proposed: proposed,
      taught: taught,
      dismissed: dismissed,
    );
  }

  /// Promote a proposed correction into the live phrasing index.
  ///
  /// This is the only way a misparse lesson becomes a lesson: the row is
  /// taught, marked, and the very next parse can replay it.
  Future<bool> teachMisparse(String key, String corrected) async {
    final db = _active;
    if (db == null) return false;
    final state = await _misparseState();
    final at = state.entries.indexWhere(
      (e) => e.key == key && e.corrected == corrected,
    );
    if (at < 0) return false;
    await teachPhrasing(key, corrected);
    final next = [...state.entries];
    next[at] = MisparseEntry(
      key: next[at].key,
      original: next[at].original,
      understood: next[at].understood,
      corrected: next[at].corrected,
      slot: next[at].slot,
      source: next[at].source,
      status: 'taught',
      count: next[at].count,
      createdAt: next[at].createdAt,
      updatedAt: DateTime.now().toIso8601String(),
    );
    await _writeMisparseState(next, state.turns);
    return true;
  }

  /// Reject a proposed correction. It stays in the ledger as evidence - the
  /// rate still counts it - but it never reaches the parser.
  Future<void> dismissMisparse(String key, String corrected) async {
    final db = _active;
    if (db == null) return;
    final state = await _misparseState();
    final at = state.entries.indexWhere(
      (e) => e.key == key && e.corrected == corrected,
    );
    if (at < 0) return;
    final next = [...state.entries];
    next[at] = MisparseEntry(
      key: next[at].key,
      original: next[at].original,
      understood: next[at].understood,
      corrected: next[at].corrected,
      slot: next[at].slot,
      source: next[at].source,
      status: 'dismissed',
      count: next[at].count,
      createdAt: next[at].createdAt,
      updatedAt: DateTime.now().toIso8601String(),
    );
    await _writeMisparseState(next, state.turns);
  }

  // --- learned answers (from keyed-model replies, replayed offline) ---------

  /// Learn one model answer for [question]. The decision (learn / agree /
  /// reject) belongs to [LearnedAnswers]; this only persists it. Returns
  /// the affected row id, or -1 when the answer was rejected.
  Future<int> learnAnswer({
    required String question,
    required String answer,
    required String source,
  }) async {
    final db = _active;
    if (db == null) return -1;
    question = NetworkIntent.redactSecrets(question);
    answer = NetworkIntent.redactSecrets(answer);
    final key = LearnedAnswers.keyFor(question);
    final existing = await _learnedCandidates(key);
    final capture = LearnedAnswers.capture(
      question: question,
      answer: answer,
      source: source,
      existing: existing,
    );
    final now = DateTime.now().toIso8601String();
    final int id;
    if (capture.action == LearnedCapture.learned) {
      id = await db.insert('learned_answer', {
        'qkey': key,
        'question': question.trim(),
        'answer': capture.candidate!.answer,
        'source': source,
        'seenCount': 1,
        'confirmed': capture.candidate!.confirmed ? 1 : 0,
        'createdAt': now,
        'lastSeenAt': now,
      });
    } else if (capture.action == LearnedCapture.agrees) {
      final row = existing.firstWhere(
        (e) => e.id == capture.existingId,
        orElse: () => existing.first,
      );
      // Awaited (this update used to float): the row is re-read below to
      // build its index doc, and a floating update could still be in flight
      // - or lost - by then.
      await db.update(
        'learned_answer',
        {
          'seenCount': row.seenCount + 1,
          // Agreement across independent model calls is confirmation.
          'confirmed': row.seenCount + 1 >= 2 ? 1 : 0,
          'lastSeenAt': now,
        },
        where: 'id = ?',
        whereArgs: [row.id],
      );
      id = row.id;
    } else {
      id = -1;
    }
    var capped = 0;
    if (id > 0) capped = await _capLearnedAnswers();
    // CONCEPT KNOWLEDGE: the same answer, filed under the concept it is
    // about, is what lets a differently-worded question retrieve it later.
    // The exact-question row above is still the tier the verbatim replay
    // serves; this only adds the tier under it. The concept's confirmation
    // follows the learned row's (a fact-checked or repeated answer starts
    // verified). Filing never throws - see [learnAnswerAsConcept].
    if (id > 0) {
      await learnAnswerAsConcept(
        question: question,
        answer: answer,
        source: source,
        qkey: key,
        confirmed: id > 0 && _captureWasConfirmed(capture),
      );
    }
    // Index just the learned row just written (the concept row was indexed
    // by [_upsertConcept]). This path used to skip the index entirely until
    // some later full sync happened to run. If the cap dropped other rows,
    // one full sync reconciles them instead.
    if (id > 0) {
      if (capped > 0) {
        await _syncDynamicKnowledge();
      } else {
        await _syncLearnedDoc(id);
      }
    }
    notifyListeners();
    return id;
  }

  /// Whether a capture decision carries day-one confirmation (the CIDR
  /// fact check passed, or the answer agreed with one already stored).
  static bool _captureWasConfirmed(LearnedCapture capture) {
    if (capture.action == LearnedCapture.agrees) return true;
    return capture.candidate?.confirmed ?? false;
  }

  /// The best learned answer for this question, or null. Exact-key match:
  /// the same wording the model answered is the wording it is replayed
  /// for; paraphrases stay with the curated corpus.
  Future<LearnedAnswer?> bestLearnedAnswer(String question) async {
    final db = _active;
    if (db == null) return null;
    final candidates = await _learnedCandidates(
      LearnedAnswers.keyFor(question),
    );
    return LearnedAnswers.pickBest(candidates);
  }

  Future<List<LearnedAnswer>> _learnedCandidates(String key) async {
    final db = _active;
    if (db == null) return const [];
    final rows = await db.query(
      'learned_answer',
      where: 'qkey = ?',
      whereArgs: [key],
      orderBy: 'lastSeenAt DESC',
      limit: 10,
    );
    return [for (final r in rows) _learnedFromRow(r)];
  }

  /// Every learned answer, newest-seen first - what the Memory screen lists.
  Future<List<Map<String, dynamic>>> allLearnedAnswers() async {
    final db = _active;
    if (db == null) return const [];
    return db.query('learned_answer', orderBy: 'lastSeenAt DESC', limit: 500);
  }

  /// Drop one learned answer by id.
  Future<void> forgetLearnedAnswer(int id) async {
    final db = _active;
    if (db == null) return;
    await db.delete('learned_answer', where: 'id = ?', whereArgs: [id]);
    await _removeDynamicDoc('learned:$id');
    notifyListeners();
  }

  /// Working memory, not an archive: beyond the cap the least-recently-seen
  /// answers are dropped. Returns how many rows went, so the caller knows
  /// whether an incremental index sync is enough or a full one must
  /// reconcile the capped-out docs.
  Future<int> _capLearnedAnswers() async {
    final db = _active;
    if (db == null) return 0;
    return db.delete(
      'learned_answer',
      where:
          'id NOT IN (SELECT id FROM learned_answer '
          'ORDER BY lastSeenAt DESC LIMIT ?)',
      whereArgs: [LearnedAnswers.maxAnswers],
    );
  }

  LearnedAnswer _learnedFromRow(Map<String, Object?> r) => LearnedAnswer(
    id: (r['id'] as num?)?.toInt() ?? 0,
    qkey: (r['qkey'] ?? '').toString(),
    question: (r['question'] ?? '').toString(),
    answer: (r['answer'] ?? '').toString(),
    source: (r['source'] ?? '').toString(),
    seenCount: (r['seenCount'] as num?)?.toInt() ?? 1,
    confirmed: (r['confirmed'] as num?)?.toInt() == 1,
    createdAt: (r['createdAt'] ?? '').toString(),
    lastSeenAt: (r['lastSeenAt'] ?? '').toString(),
  );

  // --- concept knowledge (learned answers, organized by concept) ------------

  /// Knowledge is a library, not a dumping ground, but it is the USER's
  /// library: the cap is high enough that real growth is managed through
  /// the Memory screen, not silently lost. Beyond it the stalest entries
  /// go first.
  static const int maxConcepts = 10000;

  /// Learn one model answer AND file it under the concept it is about (see
  /// [ConceptKnowledge.extractConcept]). The exact-question replay above is
  /// unchanged; this adds the tier under it. Never throws: a filing hiccup
  /// must not cost the answer that earned it.
  Future<void> learnAnswerAsConcept({
    required String question,
    required String answer,
    required String source,
    required String qkey,
    required bool confirmed,
  }) async {
    try {
      final concept = ConceptKnowledge.extractConcept(question, answer);
      if (concept == null) return;
      await _upsertConcept(
        concept: concept,
        answer: answer,
        source: source,
        origin: 'provider',
        qkey: qkey,
        confirmed: confirmed,
      );
    } catch (_) {
      // Learning never breaks a conversation.
    }
  }

  /// File one USER-WRITTEN concept entry ("Support alternative sources of
  /// knowledge, including user-written explanations"): the user's own words
  /// are knowledge the app is entitled to keep, so the entry starts
  /// verified and origin 'user'. An existing entry under the same name that
  /// agrees is reinforced; one that contradicts stays untouched and the
  /// incoming text becomes a conflict row for review, exactly as with
  /// provider answers.
  Future<void> saveConcept({
    required String concept,
    String label = '',
    required String answer,
    String summary = '',
    String beginner = '',
    String example = '',
  }) async {
    final requested = concept.trim();
    if (requested.isEmpty || answer.trim().isEmpty) return;
    final name =
        ConceptKnowledge.canonicalName(requested) ?? requested.toLowerCase();
    // The user may paste a running config or a note with credentials in it:
    // everything that goes to the store passes the same redaction the
    // capture path uses, so a secret can never become replayable knowledge.
    await _upsertConcept(
      concept: name,
      label: label.trim().isEmpty ? requested : label.trim(),
      answer: NetworkIntent.redactSecrets(answer),
      source: '',
      origin: 'user',
      qkey: '',
      confirmed: true,
      summary: NetworkIntent.redactSecrets(summary),
      beginner: NetworkIntent.redactSecrets(beginner),
      example: NetworkIntent.redactSecrets(example),
    );
    // [_upsertConcept] re-indexed the affected concept row itself.
    notifyListeners();
  }

  /// File (or reinforce) one concept entry. An agreeing repeat bumps the
  /// seen count and confirms at two independent sightings; a contradicting
  /// one is stored as its own row with status 'conflict' - the stored
  /// knowledge is never silently overwritten (Test E).
  ///
  /// Every branch re-indexes just the affected row ([_syncConceptDoc]), so
  /// callers do not each need their own knowledge sync afterwards - the
  /// one exception is a cap prune, which falls back to a full sync.
  Future<void> _upsertConcept({
    required String concept,
    required String answer,
    required String source,
    required String origin,
    required String qkey,
    bool confirmed = false,
    String label = '',
    String summary = '',
    String beginner = '',
    String example = '',
  }) async {
    final db = _active;
    if (db == null) return;
    final clean = answer.trim();
    if (clean.isEmpty) return;
    final now = DateTime.now().toIso8601String();
    final spec = ConceptKnowledge.specs[concept];
    final resolvedLabel = label.isNotEmpty ? label : (spec?.label ?? '');
    final existing = await db.query(
      'knowledge_concept',
      where: 'concept = ? AND status != ?',
      whereArgs: [concept, 'conflict'],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final row = _conceptFromRow(existing.first);
      if (ConceptKnowledge.classifyIncoming(row, clean) ==
          IncomingDecision.agrees) {
        await db.update(
          'knowledge_concept',
          {
            'seenCount': row.seenCount + 1,
            // Agreement across independent sightings is confirmation, the
            // same signal the exact replay tier uses.
            'status': (row.verified || confirmed || row.seenCount + 1 >= 2)
                ? 'confirmed'
                : row.status,
            'updatedAt': now,
          },
          where: 'id = ?',
          whereArgs: [row.id],
        );
        // Only seenCount/status moved, but status is the doc's verified
        // flag - re-index this one row instead of the whole library.
        await _syncConceptDoc(row.id);
        return;
      }
      // Contradiction: the incoming answer becomes its own conflict row for
      // the user to resolve in the Memory screen. The stored entry keeps
      // its status and its answer, byte for byte.
      final conflictId = await db.insert('knowledge_concept', {
        'concept': concept,
        'label': resolvedLabel,
        'category': spec?.category ?? '',
        'answer': clean,
        'source': source,
        'origin': origin,
        'status': 'conflict',
        'qkey': qkey,
        'seenCount': 1,
        'createdAt': now,
        'updatedAt': now,
      });
      await _syncConceptDoc(conflictId);
      return;
    }
    final newId = await db.insert('knowledge_concept', {
      'concept': concept,
      'label': resolvedLabel,
      'category': spec?.category ?? '',
      'answer': clean,
      'summary': summary,
      'beginner': beginner,
      'example': example,
      'source': source,
      'origin': origin,
      // A fact-checked answer (or a user's own entry) is confirmed from day
      // one; every other provider answer starts unverified.
      'status': confirmed ? 'confirmed' : 'unverified',
      'qkey': qkey,
      'seenCount': 1,
      'createdAt': now,
      'updatedAt': now,
    });
    // The prune is a whole-table pass, so running it per insert would make
    // growth quadratic. The cap has 100 entries of slack: checking every
    // hundredth insert bounds the library within maxConcepts + 99.
    _conceptInserts++;
    var capped = 0;
    if (_conceptInserts % 100 == 0) capped = await _capConcepts();
    if (capped > 0) {
      // The cap dropped other rows from under the index: reconcile with one
      // full sync (rare - only once the library is over the cap) instead of
      // leaving the capped-out docs searchable.
      await _syncDynamicKnowledge();
    } else {
      await _syncConceptDoc(newId);
    }
  }

  int _conceptInserts = 0;

  /// The rows read by [allConcepts], with the cheap stamp that validated
  /// them. Retrieval runs once per offline answer, and re-reading and
  /// decoding the whole library for every ask cost more than the matching
  /// (measured at test/concept_knowledge_perf_test.dart).
  List<KnowledgeConcept>? _conceptCache;
  String _conceptCacheStamp = '';

  /// Every concept entry, most recently updated first - what the Memory
  /// screen lists and what the retrieval sweep reads.
  ///
  /// A cache is safe here because the stamp (row count and newest
  /// `updatedAt`) changes on every insert, edit and delete; a write through
  /// this app therefore invalidates it without every call site remembering
  /// to. Multi-process access to one store is unsupported.
  Future<List<KnowledgeConcept>> allConcepts() async {
    final db = _active;
    if (db == null) return const [];
    final stampRows = await db.rawQuery(
      'SELECT COUNT(*) AS n, MAX(updatedAt) AS u FROM knowledge_concept',
    );
    final stamp =
        '${stampRows.isEmpty ? 0 : stampRows.single['n']}|'
        '${stampRows.isEmpty ? '' : stampRows.single['u']}';
    final cached = _conceptCache;
    if (cached != null && _conceptCacheStamp == stamp) return cached;
    final rows = await db.query(
      'knowledge_concept',
      orderBy: 'updatedAt DESC',
      limit: maxConcepts,
    );
    final list = [for (final r in rows) _conceptFromRow(r)];
    _conceptCache = list;
    _conceptCacheStamp = stamp;
    return list;
  }

  /// Retrieve the saved concept knowledge for [query], or null when nothing
  /// clears the confidence floor (see [ConceptKnowledge.retrieve]).
  Future<ConceptRetrieval?> retrieveConcepts(String query) async {
    final rows = await allConcepts();
    if (rows.isEmpty) return null;
    final sync = ConceptKnowledge.retrieve(query, rows);
    // Alias-anchored answers stand as they are; the semantic rerank only
    // speaks where tokens had nothing (or only a weak overlap did).
    if (sync != null &&
        (sync.confidence == 'high' || sync.missing.isNotEmpty)) {
      return sync;
    }
    if (!SemanticEncoderService.instance.isInstalled) return sync;
    try {
      final vec = await SemanticEncoderService.instance.encode(
        query,
        isQuery: true,
      );
      if (vec == null) return sync;
      final hits = SemanticVectorIndex.instance.search(
        vec,
        limit: 6,
        minSimilarity: 0.30,
      );
      final mapped = <({int conceptId, double similarity})>[];
      for (final hit in hits) {
        if (hit.kind != 'concept' || !hit.docId.startsWith('concept:')) {
          continue;
        }
        final id = int.tryParse(hit.docId.substring('concept:'.length));
        if (id != null) {
          mapped.add((conceptId: id, similarity: hit.score));
        }
      }
      if (mapped.isEmpty) return sync;
      return ConceptKnowledge.semanticRerank(
            query: query,
            rows: rows,
            hits: mapped,
            sync: sync,
          ) ??
          sync;
    } catch (_) {
      return sync;
    }
  }

  /// The user corrected an entry. The edited text is what the user means,
  /// so it is marked verified - the provenance line still says where the
  /// entry came from originally.
  Future<void> updateConcept(
    int id, {
    required String answer,
    String summary = '',
    String beginner = '',
    String example = '',
  }) async {
    final db = _active;
    if (db == null) return;
    await db.update(
      'knowledge_concept',
      {
        'answer': answer.trim(),
        'summary': summary.trim(),
        'beginner': beginner.trim(),
        'example': example.trim(),
        'status': 'confirmed',
        'updatedAt': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _syncConceptDoc(id);
    notifyListeners();
  }

  /// Drop one concept entry by id (a conflict row counts: resolving it IS
  /// deleting it).
  Future<void> deleteConcept(int id) async {
    final db = _active;
    if (db == null) return;
    await db.delete('knowledge_concept', where: 'id = ?', whereArgs: [id]);
    await _removeDynamicDoc('concept:$id');
    notifyListeners();
  }

  /// Remove ALL learned concept knowledge, after the caller has confirmed.
  /// The exact-question replay store is a separate table and is not touched
  /// unless its own clear is called. This one stays a full sync on purpose:
  /// it is a rare, user-confirmed wipe, and the full pass also reconciles
  /// any drift the incremental paths could have accumulated.
  Future<void> clearConcepts() async {
    final db = _active;
    if (db == null) return;
    await db.delete('knowledge_concept');
    await _syncDynamicKnowledge();
    notifyListeners();
  }

  /// Hydrate both the SQLite FTS5 index and the synchronous in-memory
  /// [UnifiedKnowledgeIndex] mirror from current learned answers and concepts.
  Future<void> syncKnowledgeIndex() async {
    final inFlight = _knowledgeSyncFuture;
    if (inFlight != null) {
      await inFlight;
      final db = _active;
      if (db != null) await UnifiedKnowledgeStore.syncStaticCorpus(db);
      return;
    }
    await _syncDynamicKnowledge(includeStatic: true);
  }

  Future<void> _syncDynamicKnowledge({bool includeStatic = false}) async {
    final db = _active;
    if (db == null) return;
    try {
      await UnifiedKnowledgeStore.ensureFts5(db);
      if (includeStatic) {
        await UnifiedKnowledgeStore.syncStaticCorpus(db);
      }
      final learnedRows = await allLearnedAnswers();
      final conceptRows = await allConcepts();
      await UnifiedKnowledgeStore.syncAllDynamic(
        db,
        learnedRows: learnedRows,
        conceptRows: conceptRows,
      );
      if (SemanticEncoderService.instance.isInstalled) {
        unawaited(
          SemanticVectorIndex.instance.syncDynamicIfReady(
            UnifiedKnowledgeIndex.allDocs(kinds: const {'learned', 'concept'}),
          ),
        );
      }
    } catch (_) {}
  }

  /// Re-index ONE learned row in the FTS5 store and the in-memory mirror,
  /// instead of deleting and re-inserting every learned/concept doc (what
  /// [_syncDynamicKnowledge] costs per write). The doc is built by
  /// [UnifiedKnowledgeStore.learnedDocFromRow] - the same builder the full
  /// sync uses - from a fresh read of the row, so edits (including the
  /// verified flag) land exactly as a full sync would put them. A row that
  /// is no longer there is removed from both tiers. Knowledge indexing must
  /// never break the write that triggered it, hence the blanket catch.
  Future<void> _syncLearnedDoc(int id) async {
    final db = _active;
    if (db == null) return;
    try {
      final rows = await db.query(
        'learned_answer',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) {
        await _removeDynamicDoc('learned:$id');
        return;
      }
      await UnifiedKnowledgeStore.ensureFts5(db);
      await UnifiedKnowledgeStore.upsertDoc(
        db,
        UnifiedKnowledgeStore.learnedDocFromRow(rows.first),
      );
      _syncSemanticDynamic();
    } catch (_) {}
  }

  /// Re-index ONE concept row; the concept twin of [_syncLearnedDoc].
  Future<void> _syncConceptDoc(int id) async {
    final db = _active;
    if (db == null) return;
    try {
      final rows = await db.query(
        'knowledge_concept',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) {
        await _removeDynamicDoc('concept:$id');
        return;
      }
      await UnifiedKnowledgeStore.ensureFts5(db);
      await UnifiedKnowledgeStore.upsertDoc(
        db,
        UnifiedKnowledgeStore.conceptDoc(_conceptFromRow(rows.first)),
      );
      _syncSemanticDynamic();
    } catch (_) {}
  }

  /// Drop ONE doc from the FTS5 store and the mirror (a learned/concept
  /// delete). Other kinds' docs are untouched.
  Future<void> _removeDynamicDoc(String docId) async {
    final db = _active;
    if (db == null) return;
    try {
      await UnifiedKnowledgeStore.ensureFts5(db);
      await UnifiedKnowledgeStore.deleteDoc(db, docId);
      _syncSemanticDynamic();
    } catch (_) {}
  }

  /// The semantic-index tail of [_syncDynamicKnowledge], shared with the
  /// incremental paths: that sync is already incremental internally (it
  /// only embeds changed docs and prunes deleted ones), and passing the
  /// in-memory doc list costs no database work.
  void _syncSemanticDynamic() {
    if (SemanticEncoderService.instance.isInstalled) {
      unawaited(
        SemanticVectorIndex.instance.syncDynamicIfReady(
          UnifiedKnowledgeIndex.allDocs(kinds: const {'learned', 'concept'}),
        ),
      );
    }
  }

  /// As [_capLearnedAnswers]: returns the deleted count for the caller.
  Future<int> _capConcepts() async {
    final db = _active;
    if (db == null) return 0;
    return db.delete(
      'knowledge_concept',
      where:
          'id NOT IN (SELECT id FROM knowledge_concept '
          'ORDER BY updatedAt DESC LIMIT ?)',
      whereArgs: [maxConcepts],
    );
  }

  KnowledgeConcept _conceptFromRow(Map<String, Object?> r) => KnowledgeConcept(
    id: (r['id'] as num?)?.toInt() ?? 0,
    concept: (r['concept'] ?? '').toString(),
    label: (r['label'] ?? '').toString(),
    category: (r['category'] ?? '').toString(),
    answer: (r['answer'] ?? '').toString(),
    summary: (r['summary'] ?? '').toString(),
    beginner: (r['beginner'] ?? '').toString(),
    example: (r['example'] ?? '').toString(),
    source: (r['source'] ?? '').toString(),
    origin: (r['origin'] ?? 'provider').toString(),
    status: (r['status'] ?? 'unverified').toString(),
    qkey: (r['qkey'] ?? '').toString(),
    seenCount: (r['seenCount'] as num?)?.toInt() ?? 1,
    createdAt: (r['createdAt'] ?? '').toString(),
    updatedAt: (r['updatedAt'] ?? '').toString(),
  );

  /// The version stamped on [exportJson]. A backup whose shape can change
  /// silently is not a backup: this is what lets a reader (a future importer,
  /// a person) tell what it is looking at before trusting it.
  /// v2: adds the learned-phrasing table.
  /// v3: adds the environment profile (one row or null).
  /// v4: adds the clarification answers.
  /// v5: includes the learned-answer replay store.
  /// v6: includes the concept-knowledge library.
  static const exportSchemaVersion = 6;

  /// Everything the app remembers, as one JSON document.
  ///
  /// This used to keep the newest 500 chat turns and nothing else about them:
  /// no conversation, so a restore could not tell which turn belonged to which
  /// chat; no title, summary or session state, so every chat came back
  /// anonymous with no memory of what it had established; no change log, so
  /// "undo that" had nothing to read; and the attempts were capped and
  /// unfiltered, detached from the builds they explain.  The export is what a
  /// person takes when they move machines or keep a record, so it now carries
  /// every table in full.
  Future<String> exportJson() async {
    final db = _active;
    if (db == null) {
      return const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': exportSchemaVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'builds': <Map<String, dynamic>>[],
        'attempts': <Map<String, dynamic>>[],
        'rules': <Map<String, dynamic>>[],
        'prefs': <String, String>{},
        'conversations': <Map<String, dynamic>>[],
        'chat': <Map<String, dynamic>>[],
        'changes': <Map<String, dynamic>>[],
        'phrasing': <Map<String, dynamic>>[],
        'learnedAnswers': <Map<String, dynamic>>[],
        'concepts': <Map<String, dynamic>>[],
        'clarificationAnswers': <Map<String, dynamic>>[],
        'environmentProfile': null,
      });
    }
    final builds = await db.query('builds', orderBy: 'id ASC');
    final attempts = await db.query('attempts', orderBy: 'id ASC');
    final rules = await db.query('rules', orderBy: 'id ASC');
    final prefs = await db.query('prefs', orderBy: 'k ASC');
    final conversations = await db.query(
      'conversations',
      orderBy: 'createdAt ASC',
    );
    final chat = await _exportChat();
    final changes = await _exportChanges();
    final phrasing = await db.query('phrasing', orderBy: 'createdAt ASC');
    final clarifications = await db.query(
      'clarification_answer',
      orderBy: 'id ASC',
    );
    final learnedAnswers = await db.query('learned_answer', orderBy: 'id ASC');
    final concepts = await db.query('knowledge_concept', orderBy: 'id ASC');
    final envRow = await db.query(
      'environment_profile',
      where: 'id = 1',
      limit: 1,
    );
    return const JsonEncoder.withIndent('  ').convert(
      StoredPrivacy.redact({
        'schemaVersion': exportSchemaVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'builds': builds,
        'attempts': attempts,
        'rules': rules,
        'prefs': {for (final row in prefs) row['k'].toString(): row['v']},
        'conversations': conversations,
        'chat': chat,
        'changes': changes,
        'phrasing': phrasing,
        'learnedAnswers': learnedAnswers,
        'concepts': concepts,
        'clarificationAnswers': clarifications,
        'environmentProfile': envRow.isEmpty
            ? null
            : EnvironmentProfile.tryDecode(
                '${envRow.first['json'] ?? ''}',
              )?.toJson(),
      }),
    );
  }

  /// Merge a backup into the current store, preserving local records.
  /// Automatically generated numeric IDs are reassigned, build/attempt links
  /// are remapped, and conflicting conversation IDs are renamed so imported
  /// chat history never joins the wrong local conversation.
  ///
  /// Matching preferences and the single environment profile use the backup
  /// value only when [preferBackupSettings] is true. History rows are merged
  /// and exact duplicates are skipped. The final replacement remains atomic
  /// and gets the same pre-merge recovery snapshot as a normal restore.
  Future<Map<String, int>> mergeJson(
    String source, {
    bool preferBackupSettings = false,
  }) async {
    if (source.length > 50 * 1024 * 1024) {
      throw const FormatException('This backup is larger than 50 MB.');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('This is not a NetBuilder backup.');
    }
    final input = Map<String, dynamic>.from(decoded);
    final version = (input['schemaVersion'] as num?)?.toInt();
    if (version == null || version < 1 || version > exportSchemaVersion) {
      throw FormatException(
        'Unsupported backup version: ${input['schemaVersion']}.',
      );
    }
    List<Map<String, dynamic>> rows(String key, {bool optional = false}) {
      final value = input[key];
      if (value == null && optional) return [];
      if (value is! List) {
        throw FormatException('Backup section "$key" is missing or invalid.');
      }
      if (value.length > 100000) {
        throw FormatException('Backup section "$key" is too large.');
      }
      return [
        for (final row in value)
          if (row is Map)
            Map<String, dynamic>.fromEntries(
              row.entries.map(
                (entry) => MapEntry(entry.key.toString(), entry.value),
              ),
            )
          else
            throw FormatException(
              'Backup section "$key" contains an invalid row.',
            ),
      ];
    }

    final sourceBuilds = rows('builds');
    final sourceAttempts = rows('attempts');
    final sourceRules = rows('rules');
    final sourceConversations = rows('conversations', optional: version < 4);
    final sourceChat = rows('chat', optional: version < 3);
    final sourceChanges = rows('changes', optional: version < 4);
    final sourcePhrasing = rows('phrasing', optional: version < 2);
    final sourceAnswers = rows('learnedAnswers', optional: version < 5);
    final sourceConcepts = rows('concepts', optional: version < 6);
    final sourceClarifications = rows(
      'clarificationAnswers',
      optional: version < 4,
    );
    final sourcePrefs = input['prefs'];
    if (sourcePrefs is! Map) {
      throw const FormatException('Backup preferences are invalid.');
    }
    final sourceEnvironment = input['environmentProfile'];
    if (sourceEnvironment != null && sourceEnvironment is! Map) {
      throw const FormatException('Backup environment profile is invalid.');
    }

    final current = Map<String, dynamic>.from(
      jsonDecode(await exportJson()) as Map,
    );
    List<Map<String, dynamic>> currentRows(String key) =>
        ((current[key] as List?) ?? const [])
            .whereType<Map>()
            .map(
              (row) => Map<String, dynamic>.fromEntries(
                row.entries.map(
                  (entry) => MapEntry(entry.key.toString(), entry.value),
                ),
              ),
            )
            .toList();
    String signature(Map<String, dynamic> row, List<String> fields) =>
        jsonEncode({
          for (final field in fields)
            if (row.containsKey(field)) field: row[field],
        });
    int idOf(Map<String, dynamic> row) => (row['id'] as num?)?.toInt() ?? 0;
    int nextId(List<Map<String, dynamic>> rows, {String key = 'id'}) =>
        rows.fold<int>(0, (max, row) {
          final id = (row[key] as num?)?.toInt() ?? 0;
          return id > max ? id : max;
        }) +
        1;

    final added = <String, int>{};
    int putUnique(
      List<Map<String, dynamic>> target,
      Map<String, dynamic> row,
      List<String> fields,
    ) {
      final key = signature(row, fields);
      if (target.any((existing) => signature(existing, fields) == key)) {
        return 0;
      }
      target.add(row);
      return 1;
    }

    final builds = currentRows('builds');
    final buildIds = <int, int>{};
    var buildNext = nextId(builds);
    const buildKey = [
      'projectName',
      'instruction',
      'intentJson',
      'target',
      'createdAt',
    ];
    for (final sourceRow in sourceBuilds) {
      final row = Map<String, dynamic>.from(sourceRow);
      final duplicate = builds
          .where(
            (existing) =>
                signature(existing, buildKey) == signature(row, buildKey),
          )
          .firstOrNull;
      if (duplicate != null) {
        final oldId = idOf(row);
        if (oldId > 0) buildIds[oldId] = idOf(duplicate);
        continue;
      }
      final oldId = idOf(row);
      row['id'] = buildNext++;
      builds.add(row);
      if (oldId > 0) buildIds[oldId] = idOf(row);
      added['builds'] = (added['builds'] ?? 0) + 1;
    }

    final attempts = currentRows('attempts');
    var attemptNext = nextId(attempts);
    const attemptKey = [
      'buildId',
      'projectName',
      'instruction',
      'intentJson',
      'target',
      'status',
      'createdAt',
      'updatedAt',
    ];
    for (final sourceRow in sourceAttempts) {
      final row = Map<String, dynamic>.from(sourceRow);
      final oldBuildId = (row['buildId'] as num?)?.toInt();
      row['buildId'] = oldBuildId == null ? null : buildIds[oldBuildId];
      if (putUnique(attempts, row, attemptKey) == 1) {
        row['id'] = attemptNext++;
        added['attempts'] = (added['attempts'] ?? 0) + 1;
      }
    }

    final rules = currentRows('rules');
    var ruleNext = nextId(rules);
    for (final sourceRow in sourceRules) {
      final row = Map<String, dynamic>.from(sourceRow);
      const fields = ['ruleText', 'targets'];
      final duplicate = rules
          .where(
            (existing) => signature(existing, fields) == signature(row, fields),
          )
          .firstOrNull;
      if (duplicate != null) {
        duplicate['hits'] = [
          duplicate['hits'],
          row['hits'],
        ].whereType<num>().fold<int>(0, (a, b) => a > b ? a : b.toInt());
        duplicate['misses'] = [
          duplicate['misses'],
          row['misses'],
        ].whereType<num>().fold<int>(0, (a, b) => a > b ? a : b.toInt());
      } else {
        row['id'] = ruleNext++;
        rules.add(row);
        added['rules'] = (added['rules'] ?? 0) + 1;
      }
    }

    final prefs = Map<String, dynamic>.from(
      current['prefs'] as Map? ?? const {},
    );
    var preferenceAdds = 0;
    for (final entry in sourcePrefs.entries) {
      final key = entry.key.toString();
      if (RegExp(
        r'(api.?key|password|secret|token|credential)',
        caseSensitive: false,
      ).hasMatch(key)) {
        continue;
      }
      if (!prefs.containsKey(key)) preferenceAdds++;
      if (preferBackupSettings || !prefs.containsKey(key)) {
        prefs[key] = entry.value;
      }
    }
    added['prefs'] = preferenceAdds;

    final conversations = currentRows('conversations');
    final conversationMap = <String, String>{};
    const conversationFields = [
      'title',
      'project',
      'createdAt',
      'updatedAt',
      'summary',
      'summaryUpToId',
      'stateJson',
    ];
    for (final sourceRow in sourceConversations) {
      final row = Map<String, dynamic>.from(sourceRow);
      final original = '${row['id'] ?? ''}';
      final sameId = conversations
          .where((existing) => existing['id'] == original)
          .firstOrNull;
      if (sameId == null) {
        conversations.add(row);
        conversationMap[original] = original;
        added['conversations'] = (added['conversations'] ?? 0) + 1;
      } else if (signature(sameId, conversationFields) ==
          signature(row, conversationFields)) {
        conversationMap[original] = original;
      } else {
        final digest = sha256
            .convert(utf8.encode(signature(row, conversationFields)))
            .toString()
            .substring(0, 12);
        var renamed = '$original-import-$digest';
        var collision = 1;
        while (true) {
          final existing = conversations
              .where((candidate) => candidate['id'] == renamed)
              .firstOrNull;
          if (existing == null) {
            row['id'] = renamed;
            conversations.add(row);
            conversationMap[original] = renamed;
            added['conversations'] = (added['conversations'] ?? 0) + 1;
            break;
          }
          if (signature(existing, conversationFields) ==
              signature(row, conversationFields)) {
            conversationMap[original] = renamed;
            break;
          }
          renamed = '$original-import-$digest-${collision++}';
        }
      }
    }

    final chat = currentRows('chat');
    var chatNext = nextId(chat);
    const chatKey = [
      'conversation',
      'role',
      'text',
      'images',
      'actions',
      'executed',
      'createdAt',
      'source',
    ];
    for (final sourceRow in sourceChat) {
      final row = Map<String, dynamic>.from(sourceRow);
      final sourceConversation = '${row['conversation'] ?? 'default'}';
      row['conversation'] =
          conversationMap[sourceConversation] ?? sourceConversation;
      if (putUnique(chat, row, chatKey) == 1) {
        row['id'] = chatNext++;
        added['chat'] = (added['chat'] ?? 0) + 1;
      }
    }

    final changes = currentRows('changes');
    var changeNext = nextId(changes, key: 'actionId');
    const changeKey = [
      'conversation',
      'device',
      'interface',
      'field',
      'oldValue',
      'newValue',
      'source',
      'createdAt',
      'undoneAt',
    ];
    for (final sourceRow in sourceChanges) {
      final row = Map<String, dynamic>.from(sourceRow);
      final sourceConversation = '${row['conversation'] ?? 'default'}';
      row['conversation'] =
          conversationMap[sourceConversation] ?? sourceConversation;
      if (putUnique(changes, row, changeKey) == 1) {
        row.remove('id');
        row['actionId'] = changeNext++;
        added['changes'] = (added['changes'] ?? 0) + 1;
      }
    }

    final phrasing = currentRows('phrasing');
    for (final sourceRow in sourcePhrasing) {
      final row = Map<String, dynamic>.from(sourceRow);
      final duplicate = phrasing
          .where((existing) => existing['phrasing'] == row['phrasing'])
          .firstOrNull;
      if (duplicate == null) {
        phrasing.add(row);
        added['phrasing'] = (added['phrasing'] ?? 0) + 1;
      } else if (preferBackupSettings) {
        duplicate['rewrite'] = row['rewrite'];
        duplicate['createdAt'] = row['createdAt'];
      }
    }

    final answers = currentRows('learnedAnswers');
    var answerNext = nextId(answers);
    const answerKey = ['qkey', 'question', 'answer', 'source'];
    for (final sourceRow in sourceAnswers) {
      final row = Map<String, dynamic>.from(sourceRow);
      final duplicate = answers
          .where(
            (existing) =>
                signature(existing, answerKey) == signature(row, answerKey),
          )
          .firstOrNull;
      if (duplicate == null) {
        row['id'] = answerNext++;
        answers.add(row);
        added['learnedAnswers'] = (added['learnedAnswers'] ?? 0) + 1;
      } else {
        final oldCount = (duplicate['seenCount'] as num?)?.toInt() ?? 1;
        final newCount = (row['seenCount'] as num?)?.toInt() ?? 1;
        duplicate['seenCount'] = oldCount > newCount ? oldCount : newCount;
        duplicate['confirmed'] =
            duplicate['confirmed'] == 1 || row['confirmed'] == 1 ? 1 : 0;
        if ('${row['lastSeenAt'] ?? ''}'.compareTo(
              '${duplicate['lastSeenAt'] ?? ''}',
            ) >
            0) {
          duplicate['lastSeenAt'] = row['lastSeenAt'];
        }
      }
    }

    final clarifications = currentRows('clarificationAnswers');
    var clarificationNext = nextId(clarifications);
    const clarificationKey = [
      'question_id',
      'answer',
      'venue',
      'scale',
      'created_at',
    ];
    for (final sourceRow in sourceClarifications) {
      final row = Map<String, dynamic>.from(sourceRow);
      if (putUnique(clarifications, row, clarificationKey) == 1) {
        row['id'] = clarificationNext++;
        added['clarificationAnswers'] =
            (added['clarificationAnswers'] ?? 0) + 1;
      }
    }

    // Concept knowledge merges like the exact replay, with one honesty
    // rule on top: the same concept learned with a DIFFERENT answer on the
    // other device is a contradiction, not a duplicate - it arrives as a
    // conflict row for review instead of silently joining the library.
    final concepts = currentRows('concepts');
    var conceptNext = nextId(concepts);
    const conceptKey = ['concept', 'answer'];
    for (final sourceRow in sourceConcepts) {
      final row = Map<String, dynamic>.from(sourceRow);
      final duplicate = concepts
          .where(
            (existing) =>
                signature(existing, conceptKey) == signature(row, conceptKey),
          )
          .firstOrNull;
      if (duplicate != null) {
        final oldCount = (duplicate['seenCount'] as num?)?.toInt() ?? 1;
        final newCount = (row['seenCount'] as num?)?.toInt() ?? 1;
        duplicate['seenCount'] = oldCount > newCount ? oldCount : newCount;
        duplicate['status'] =
            '${duplicate['status']}' == 'confirmed' ||
                '${row['status']}' == 'confirmed'
            ? 'confirmed'
            : duplicate['status'];
        if ('${row['updatedAt'] ?? ''}'.compareTo(
              '${duplicate['updatedAt'] ?? ''}',
            ) >
            0) {
          duplicate['updatedAt'] = row['updatedAt'];
        }
        continue;
      }
      if ('${row['status']}' != 'conflict') {
        final clash = concepts.any(
          (existing) =>
              existing['concept'] == row['concept'] &&
              '${existing['status']}' != 'conflict',
        );
        if (clash) row['status'] = 'conflict';
      }
      row['id'] = conceptNext++;
      concepts.add(row);
      added['concepts'] = (added['concepts'] ?? 0) + 1;
    }

    var environment = current['environmentProfile'];
    if (sourceEnvironment != null &&
        (environment == null ||
            (preferBackupSettings &&
                jsonEncode(environment) != jsonEncode(sourceEnvironment)))) {
      environment = sourceEnvironment;
      added['environmentProfile'] = 1;
    } else {
      added['environmentProfile'] = 0;
    }

    final merged = <String, dynamic>{
      ...current,
      'schemaVersion': exportSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'builds': builds,
      'attempts': attempts,
      'rules': rules,
      'prefs': prefs,
      'conversations': conversations,
      'chat': chat,
      'changes': changes,
      'phrasing': phrasing,
      'learnedAnswers': answers,
      'concepts': concepts,
      'clarificationAnswers': clarifications,
      'environmentProfile': environment,
    };
    await restoreJson(jsonEncode(merged));
    return added;
  }

  /// Restore a full memory export atomically. The input is checked before the
  /// transaction starts; if any row is malformed or violates the local
  /// schema, SQLite rolls the replacement back and leaves current memory
  /// intact. This replaces the app database only; operating-system
  /// credentials remain in the secure vault and are never imported.
  Future<Map<String, int>> restoreJson(String source) async {
    final db = _active;
    if (db == null) throw StateError('Local memory is not available.');
    if (source.length > 50 * 1024 * 1024) {
      throw const FormatException('This backup is larger than 50 MB.');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('Backup must be a JSON object.');
    }
    final backup = Map<String, dynamic>.from(decoded);
    final version = (backup['schemaVersion'] as num?)?.toInt();
    if (version == null || version < 1 || version > exportSchemaVersion) {
      throw FormatException(
        'Unsupported backup version: ${backup['schemaVersion']}.',
      );
    }

    List<Map<String, dynamic>> rows(String key, {bool optional = false}) {
      final raw = backup[key];
      if (raw == null && optional) return const [];
      if (raw is! List) {
        throw FormatException('Backup section "$key" is missing or invalid.');
      }
      if (raw.length > 100000) {
        throw FormatException('Backup section "$key" is too large.');
      }
      return [
        for (final row in raw)
          if (row is Map)
            Map<String, dynamic>.fromEntries(
              row.entries.map((e) => MapEntry(e.key.toString(), e.value)),
            )
          else
            throw FormatException(
              'Backup section "$key" contains an invalid row.',
            ),
      ];
    }

    final builds = rows('builds');
    final attempts = rows('attempts');
    final rules = rows('rules');
    final conversations = rows('conversations', optional: version < 4);
    final chat = rows('chat', optional: version < 3);
    final changes = rows('changes', optional: version < 4);
    final phrasing = rows('phrasing', optional: version < 2);
    final learnedAnswers = rows('learnedAnswers', optional: version < 5);
    final concepts = rows('concepts', optional: version < 6);
    final clarifications = rows('clarificationAnswers', optional: version < 4);
    final prefRaw = backup['prefs'];
    if (prefRaw is! Map) {
      throw const FormatException('Backup preferences are invalid.');
    }
    final prefs = <Map<String, dynamic>>[
      for (final entry in prefRaw.entries)
        if (!RegExp(
          r'(api.?key|password|secret|token|credential)',
          caseSensitive: false,
        ).hasMatch(entry.key.toString()))
          {'k': entry.key.toString(), 'v': entry.value?.toString() ?? ''},
    ];
    final env = backup['environmentProfile'];
    if (env != null && env is! Map) {
      throw const FormatException('Backup environment profile is invalid.');
    }
    final total =
        builds.length +
        attempts.length +
        rules.length +
        conversations.length +
        chat.length +
        changes.length +
        phrasing.length +
        learnedAnswers.length +
        concepts.length +
        clarifications.length +
        prefs.length;
    if (total > 150000) {
      throw const FormatException('This backup contains too many records.');
    }

    // Keep one automatic recovery point next to the app data before replacing
    // the live store. A failed write aborts the restore before any rows change.
    if (injected == null && db.path != ':memory:') {
      final support = await getApplicationSupportDirectory();
      final guard = Directory(p.join(support.path, 'restore-guard'));
      await guard.create(recursive: true);
      await File(
        p.join(guard.path, 'memory-before-last-restore.json'),
      ).writeAsString(await exportJson(), flush: true);
    }

    final replacements = <String, List<Map<String, dynamic>>>{
      'builds': builds,
      'attempts': attempts,
      'rules': rules,
      'prefs': prefs,
      'conversations': conversations,
      'changes': changes,
      'chat': [
        for (final raw in chat)
          {
            for (final entry in raw.entries)
              if (entry.key != 'images' &&
                  entry.key != 'actions' &&
                  entry.key != 'executed')
                entry.key: entry.value,
            'imagesJson': jsonEncode(raw['images'] ?? const []),
            'actionsJson': jsonEncode(raw['actions'] ?? const []),
            'executedJson': jsonEncode(raw['executed'] ?? const []),
          },
      ],
      'phrasing': phrasing,
      'learned_answer': learnedAnswers,
      'knowledge_concept': concepts,
      'clarification_answer': clarifications,
      'environment_profile': env == null
          ? const []
          : [
              {
                'id': 1,
                'json': jsonEncode(env),
                'updatedAt': DateTime.now().toIso8601String(),
              },
            ],
    };

    final restored = <String, int>{};
    await db.transaction((txn) async {
      for (final entry in replacements.entries) {
        final columns = (await txn.rawQuery(
          'PRAGMA table_info(${entry.key})',
        )).map((column) => column['name'].toString()).toSet();
        await txn.delete(entry.key);
        for (final raw in entry.value) {
          final row = StoredPrivacy.row({
            for (final field in raw.entries)
              if (columns.contains(field.key)) field.key: field.value,
          });
          if (row.isNotEmpty) await txn.insert(entry.key, row);
        }
        restored[entry.key] = entry.value.length;
      }
    });
    notifyListeners();
    return restored;
  }

  /// Reapply the automatic pre-restore snapshot. [restoreJson] first saves
  /// the current state over that snapshot, so this remains a reversible
  /// one-step toggle rather than a destructive undo.
  Future<Map<String, int>> restoreLastRestoreGuard() async {
    if (injected != null) {
      throw StateError(
        'A file-based recovery copy is not available for this store.',
      );
    }
    final support = await getApplicationSupportDirectory();
    final file = File(
      p.join(support.path, 'restore-guard', 'memory-before-last-restore.json'),
    );
    if (!await file.exists()) {
      throw StateError('No automatic restore copy is available yet.');
    }
    return restoreJson(await file.readAsString());
  }

  Future<bool> hasRestoreGuard() async {
    if (injected != null) return false;
    final support = await getApplicationSupportDirectory();
    return File(
      p.join(support.path, 'restore-guard', 'memory-before-last-restore.json'),
    ).exists();
  }

  /// Every chat row, oldest first and uncapped, with the conversation it
  /// belongs to. The three JSON columns are decoded into real JSON so the
  /// exported file is one document to read and re-encode, not a list of
  /// escaped strings.
  Future<List<Map<String, dynamic>>> _exportChat() async {
    final db = _active;
    if (db == null) return const [];
    final rows = await db.rawQuery('''
SELECT c.*, a.removedCount AS auditRemovedCount FROM chat c
LEFT JOIN chat_inventory_audit a ON a.messageId = c.id ORDER BY c.id ASC
''');
    return [
      for (final row in rows)
        _exportChatRow(
          {...row}
            ..removeWhere((k, v) => k == 'auditRemovedCount' && v == null),
        ),
    ];
  }

  /// One chat row for the export: the same fields, with the three JSON
  /// columns decoded so the file is a document to read rather than a list of
  /// escaped strings. A column that will not parse is kept as its stored text
  /// - losing a whole turn over one bad attachment list helps nobody.
  static Map<String, dynamic> _exportChatRow(Map<String, Object?> row) {
    final out = <String, dynamic>{};
    for (final entry in row.entries) {
      if (entry.key.endsWith('Json')) continue;
      out[entry.key] = entry.value;
    }
    out['images'] = _decoded(row['imagesJson']);
    out['actions'] = _decoded(row['actionsJson']);
    out['executed'] = _decoded(row['executedJson']);
    return out;
  }

  /// The change log, oldest first. Every row is kept, including the undone
  /// ones and the `undoneAt` stamp: a change that was reverted is part of the
  /// history, and dropping the undo flag would offer the same edit twice.
  Future<List<Map<String, dynamic>>> _exportChanges() async {
    final db = _active;
    if (db == null) return const [];
    return db.query('changes', orderBy: 'actionId ASC');
  }

  /// One JSON column as JSON, falling back to the stored text when it is not
  /// parseable so an export never loses a row over one bad value.
  static dynamic _decoded(dynamic column) {
    final text = (column ?? '').toString();
    if (text.isEmpty) return const [];
    try {
      return jsonDecode(text);
    } catch (_) {
      return text;
    }
  }

  // --- conversation ------------------------------------------------------
  // The chat is persisted so "keep going" survives a restart, and so an
  // instruction the user gave three turns ago is still in context.

  Future<int> logChat(
    ChatMessage message, {
    String conversation = 'default',
  }) async {
    await _protectText(conversation, message.text);
    final row = StoredPrivacy.row(message.toMap());
    row.remove('id');
    row['conversation'] = conversation.trim().isEmpty
        ? 'default'
        : conversation.trim();
    final id = await _active!.insert('chat', row);
    await _pruneChat();
    notifyListeners();
    return id;
  }

  /// Checkpoints follow their chat row's normal deletion and retention.
  static Future<void> _createPlanCheckpoints(DatabaseExecutor db) async {
    // No prompts, interface addresses, names, or checkpoint payloads.
    await db.execute('''
CREATE TABLE IF NOT EXISTS chat_inventory_audit (
 messageId INTEGER PRIMARY KEY, removedCount INTEGER NOT NULL
)''');
    await db.execute('''
CREATE TRIGGER IF NOT EXISTS delete_chat_inventory_audit AFTER DELETE ON chat
BEGIN
 DELETE FROM chat_inventory_audit WHERE messageId = OLD.id;
END''');

    await db.execute('''
CREATE TABLE IF NOT EXISTS chat_plan_checkpoint(
 messageId INTEGER PRIMARY KEY,
 conversation TEXT NOT NULL,
 stateJson TEXT NOT NULL
)''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS chat_plan_checkpoint_conversation ON chat_plan_checkpoint(conversation, messageId DESC)',
    );
    await db.execute('''
CREATE TRIGGER IF NOT EXISTS delete_chat_plan_checkpoint AFTER DELETE ON chat
BEGIN
 DELETE FROM chat_plan_checkpoint WHERE messageId = OLD.id;
END''');
  }

  /// Records a completed stored-privacy migration. The table is created on
  /// every open; this only adds the row.
  static Future<void> _markPrivacyMigrationDone(Database db) => db.insert(
    'store_meta',
    {'key': _privacyMigrationKey, 'value': '1'},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  static Future<bool> _privacyMigrationDone(Database db) async {
    final rows = await db.query(
      'store_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_privacyMigrationKey],
    );
    return rows.isNotEmpty;
  }

  Future<void> saveChatPlanCheckpoint(
    String conversation,
    int id,
    String json,
  ) async {
    final db = _active;
    if (db == null || json.isEmpty) return;
    // This feature stores recent local plan checkpoints, not an unlimited
    // archive or oversized authored attachments.
    if (utf8.encode(json).length > 256 * 1024) return;
    final safe = StoredPrivacy.redact(json, 'stateJson');
    await db.rawInsert(
      '''
INSERT OR IGNORE INTO chat_plan_checkpoint(messageId, conversation, stateJson)
SELECT id, conversation, ? FROM chat WHERE id = ? AND conversation = ? AND role = 'user'
''',
      [safe, id, conversation],
    );
    await db.rawDelete(
      '''
DELETE FROM chat_plan_checkpoint WHERE messageId IN (
 SELECT messageId FROM chat_plan_checkpoint WHERE conversation = ? ORDER BY messageId DESC LIMIT -1 OFFSET 40
)
''',
      [conversation],
    );
    final stored = await db.query(
      'conversations',
      columns: ['stateJson'],
      where: 'id = ?',
      whereArgs: [conversation],
      limit: 1,
    );
    if (stored.isNotEmpty && stored.first['stateJson'] is String) {
      await _recordInventoryAudit(
        db,
        conversation,
        stored.first['stateJson'] as String,
      );
    }
  }

  Future<bool> hasChatPlanCheckpoint(String conversation, int id) async {
    final db = _active;
    if (db == null) return false;
    final rows = await db.query(
      'chat_plan_checkpoint',
      columns: ['messageId'],
      where: 'conversation = ? AND messageId = ?',
      whereArgs: [conversation, id],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Fork exactly before an owned user turn. The source and external
  /// artifacts are left alone. Old action buttons and attachment paths do
  /// not travel into a project where their authority no longer applies.
  Future<bool> forkBeforeChatMessage(
    String conversation,
    int messageId,
    String destination,
  ) async {
    final db = _active;
    if (db == null ||
        conversation.isEmpty ||
        destination.isEmpty ||
        destination == conversation) {
      return false;
    }
    final result = await db.transaction((tx) async {
      final cut = await tx.rawQuery(
        '''
SELECT p.stateJson, v.title FROM chat_plan_checkpoint p
JOIN chat c ON c.id = p.messageId AND c.conversation = p.conversation
LEFT JOIN conversations v ON v.id = p.conversation
WHERE c.conversation = ? AND c.id = ? AND c.role = 'user'
''',
        [conversation, messageId],
      );
      if (cut.isEmpty) return false;
      String retarget(String value) {
        final copy = Map<String, dynamic>.from(jsonDecode(value) as Map);
        copy['project'] = destination;
        final encoded = copy['intentJson'];
        if (encoded is String && encoded.isNotEmpty) {
          final intent = NetworkIntent.fromJson(
            Map<String, dynamic>.from(jsonDecode(encoded) as Map),
          );
          copy['intentJson'] = jsonEncode(
            intent
                .copyWith(projectName: destination)
                .toJson(includeSecrets: false),
          );
        }
        return jsonEncode(copy);
      }

      final state = retarget(cut.single['stateJson'] as String);
      final title = (cut.single['title'] ?? '').toString().trim();
      final now = DateTime.now().toIso8601String();
      await tx.insert('conversations', {
        'id': destination,
        'title': title.isEmpty
            ? 'Reverted plan'
            : 'Reverted: ${title.length > 90 ? title.substring(0, 90) : title}',
        'project': destination,
        'createdAt': now,
        'updatedAt': now,
        'stateJson': state,
      });
      final prefix = await tx.rawQuery(
        '''
SELECT c.role,c.text,c.createdAt,c.source,p.stateJson AS checkpoint
FROM chat c LEFT JOIN chat_plan_checkpoint p ON p.messageId = c.id AND p.conversation = c.conversation
WHERE c.conversation = ? AND c.id < ? ORDER BY c.id ASC
''',
        [conversation, messageId],
      );
      for (final row in prefix) {
        final id = await tx.insert('chat', {
          'conversation': destination,
          'role': row['role'],
          'text': row['text'],
          'createdAt': row['createdAt'],
          'source': row['source'],
        });
        final checkpoint = row['checkpoint'];
        if (checkpoint is String) {
          await tx.insert('chat_plan_checkpoint', {
            'messageId': id,
            'conversation': destination,
            'stateJson': retarget(checkpoint),
          });
        }
      }
      await tx.insert('chat', {
        'conversation': destination,
        'role': 'system',
        'createdAt': now,
        'text':
            'Reverted to the local plan before the selected message. The original chat is unchanged in Chats. Simulator changes and external files were not reverted.',
      });
      return true;
    });
    if (result) notifyListeners();
    return result;
  }

  Future<({SessionState before, LocalPlanDiff diff})?> _latestLocalEdit(
    DatabaseExecutor db,
    String conversation,
    int messageId,
  ) async {
    final rows = await db.rawQuery(
      '''
SELECT p.stateJson AS priorState, c.createdAt AS turnTime, v.stateJson AS currentState
FROM chat c
JOIN chat_plan_checkpoint p ON p.messageId = c.id AND p.conversation = c.conversation
JOIN conversations v ON v.id = c.conversation
WHERE c.conversation = ? AND c.id = ? AND c.role = 'user'
AND NOT EXISTS (
  SELECT 1 FROM chat later WHERE later.conversation = c.conversation
  AND later.role = 'user' AND later.id > c.id
)
''',
      [conversation, messageId],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final before = SessionState.decode(row['priorState'] as String);
    final current = SessionState.decode(row['currentState'] as String);
    if (current.requestOutcomeTurnCreatedAt != row['turnTime'] ||
        current.requestOutcomeJson.isEmpty) {
      return null;
    }
    final saved = LocalPlanDiff.decodePlan(current.intentJson);
    if (saved == null) return null;
    final outcome = jsonDecode(current.requestOutcomeJson) as Map;
    if (outcome['candidatePlan'] is! Map ||
        outcome['disposition'] != 'commit') {
      return null;
    }
    final candidate = NetworkIntent.fromJson(
      Map<String, dynamic>.from(outcome['candidatePlan'] as Map),
    );
    if (candidate.buildRevision != saved.buildRevision) return null;
    final old = LocalPlanDiff.decodePlan(before.intentJson);
    final diff = LocalPlanDiff.between(old, saved);
    return diff.isEmpty ? null : (before: before, diff: diff);
  }

  Future<LocalPlanDiff?> latestLocalPlanDiff(
    String conversation,
    int messageId,
  ) async {
    final db = _active;
    if (db == null) return null;
    return (await _latestLocalEdit(db, conversation, messageId))?.diff;
  }

  /// Restore only the latest actual chat mutation if the previewed local
  /// revisions still match. The receipt and state commit together. This does
  /// not touch the transcript tail, generated files, credentials or devices.
  Future<bool> undoLatestLocalChatPlan(
    String conversation,
    int messageId,
    LocalPlanDiff approved,
  ) async {
    final db = _active;
    if (db == null) return false;
    final restored = await db.transaction((tx) async {
      final current = await _latestLocalEdit(tx, conversation, messageId);
      if (current == null ||
          current.diff.afterPlan.buildRevision !=
              approved.afterPlan.buildRevision ||
          current.diff.beforePlan?.buildRevision !=
              approved.beforePlan?.buildRevision) {
        return false;
      }
      final before = current.before;
      final state = SessionState(
        project: conversation,
        intentJson: before.intentJson,
        briefJson: before.briefJson,
        lastBrief: before.lastBrief,
      );
      final now = DateTime.now().toIso8601String();
      await tx.update(
        'conversations',
        {
          'stateJson': StoredPrivacy.redact(state.encode(), 'stateJson'),
          'summary': '',
          'summaryUpToId': 0,
          'updatedAt': now,
        },
        where: 'id = ?',
        whereArgs: [conversation],
      );
      await tx.insert('chat', {
        'conversation': conversation,
        'role': 'system',
        'createdAt': now,
        'text':
            'Undid the last local plan edit. Earlier messages are kept for reference. Simulator changes, external files, and credentials were not undone.',
      });
      return true;
    });
    if (restored) notifyListeners();
    return restored;
  }

  Future<void> updateChat(int id, ChatMessage message) async {
    final existing = await _active!.query(
      'chat',
      columns: ['conversation'],
      where: 'id=?',
      whereArgs: [id],
      limit: 1,
    );
    await _protectText(
      existing.isEmpty ? 'default' : '${existing.first['conversation']}',
      message.text,
    );
    final row = StoredPrivacy.row(message.toMap());
    row.remove('id');
    await _active!.update('chat', row, where: 'id=?', whereArgs: [id]);
    notifyListeners();
  }

  /// Replace a turn in place when the user edits it. Resolve turns created in
  /// the current screen by their original timestamp and text when they do not
  /// yet carry a database id.
  Future<int?> replaceChatMessage({
    required String conversation,
    required ChatMessage previous,
    required ChatMessage replacement,
  }) async {
    final db = _active;
    final name = conversation.trim();
    if (db == null || name.isEmpty) return null;
    final List<Map<String, Object?>> rows;
    if (previous.id != null) {
      rows = await db.query(
        'chat',
        columns: ['id'],
        where: 'id = ? AND conversation = ?',
        whereArgs: [previous.id, name],
        limit: 1,
      );
    } else {
      rows = await db.query(
        'chat',
        columns: ['id'],
        where: 'conversation = ? AND createdAt = ? AND role = ? AND text = ?',
        whereArgs: [
          name,
          previous.createdAt,
          previous.role,
          StoredPrivacy.redact(previous.text),
        ],
        orderBy: 'id ASC',
        limit: 1,
      );
    }
    if (rows.isEmpty) return null;
    final id = (rows.first['id'] as num).toInt();
    await _protectText(name, replacement.text);
    final row = StoredPrivacy.row(replacement.toMap())..remove('id');
    await db.update(
      'chat',
      row,
      where: 'id = ? AND conversation = ?',
      whereArgs: [id, name],
    );
    notifyListeners();
    return id;
  }

  static Future<void> _protectText(String project, String text) async {
    if (NetworkIntent.redactSecrets(text) != text) {
      await SecretVault.protectText(project, text);
    }
  }

  static Future<Map<String, dynamic>> _storedRow(
    String project,
    Map<String, dynamic> row,
  ) async {
    for (final value in row.values.whereType<String>()) {
      await _protectText(project, value);
      await _protectStructuredSecrets(project, value);
    }
    return StoredPrivacy.row(row);
  }

  /// Idempotent upgrade: secure credentials first, then redact legacy rows.
  String privacyError = '';
  static const _privacyMigrationKey = 'stored_privacy_migration';

  /// The ONE-TIME upgrade of pre-redaction rows. Everything the app writes
  /// today is already sanitized on the way in, and re-walking every table on
  /// every launch cost seconds on a real history (hundreds of builds,
  /// transcripts thousands of characters long) and blew the startup deadline
  /// - "using safe defaults" - on machines whose store was exactly the one
  /// this pass exists to protect. A completed run records itself in
  /// `store_meta`; to walk the tables again, delete that row.
  ///
  /// The marker must not be `PRAGMA user_version`. sqflite owns that counter
  /// for the schema version and stamps it (16) on every open, so a gate read
  /// from it always reported "done" and this migration never ran on a real
  /// launch. Its test opened the store without a version and so never saw it.
  Future<void> migrateStoredPrivacy() async {
    final db = _active;
    if (db == null) return;
    await db.rawQuery('PRAGMA secure_delete = ON');
    if (await _privacyMigrationDone(db)) return;
    await _migrateStoredPrivacyOnce(db);
    await _markPrivacyMigrationDone(db);
  }

  Future<void> _migrateStoredPrivacyOnce(Database db) async {
    final projects = await db.rawQuery(
      'SELECT projectName FROM builds UNION SELECT projectName FROM attempts',
    );
    final groups = <String, Set<String>>{};
    for (final row in projects) {
      final name = '${row['projectName']}';
      final legacy = name.trim().toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9_-]'),
        '_',
      );
      (groups[legacy] ??= {}).add(name.trim().toLowerCase());
    }
    for (final group in groups.values.where((g) => g.length == 1)) {
      await SecretVault.migrateLegacy(group.single);
    }
    for (final table in [
      'builds',
      'attempts',
      'chat',
      'conversations',
      'changes',
      'phrasing',
      'prefs',
      'clarification_answer',
      'rules',
      'learned_answer',
      'environment_profile',
    ]) {
      final rows = await db.rawQuery(
        'SELECT rowid AS _privacyRowId, * FROM $table',
      );
      for (final row in rows) {
        final id = row['_privacyRowId'];
        final original = Map<String, dynamic>.from(row)
          ..remove('_privacyRowId');
        final clean = StoredPrivacy.row(original);
        if (jsonEncode(original) == jsonEncode(clean)) continue;
        final project =
            '${row['projectName'] ?? row['conversation'] ?? (table == 'conversations' ? row['id'] : 'default')}';
        for (final value in original.values.whereType<String>()) {
          await _protectText(project, value);
          await _protectStructuredSecrets(project, value);
        }
        await db.update(table, clean, where: 'rowid=?', whereArgs: [id]);
      }
    }
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    // Stores written before the brief accumulator was bounded may still hold
    // megabyte paragraphs in the keystore; trim them once, here, where the
    // migration is already the place that touches every project.
    try {
      await SecretVault.normalizeBriefs();
    } catch (_) {
      // The keystore being unreadable is reported by the loaders that need
      // it; trimming is an optimization, never a startup blocker.
    }
    privacyError = '';
    for (final group in groups.values.where((g) => g.length > 1)) {
      if (!await SecretVault.hasLegacyCredentials(group.first)) continue;
      for (final project in group) {
        if ((await SecretVault.load(project)).isEmpty) {
          privacyError =
              'Some older project names shared a credential slot. '
              'Re-enter credentials for those projects to keep them separate.';
        }
      }
    }
  }

  static Future<void> _protectStructuredSecrets(
    String project,
    dynamic value,
  ) async {
    if (value is String) {
      try {
        await _protectStructuredSecrets(project, jsonDecode(value));
      } on FormatException {
        /* ordinary text */
      }
    } else if (value is Map) {
      if (value.containsKey('security') || value.containsKey('nodes')) {
        final found = SecretVault.extract(Map<String, dynamic>.from(value))
          ..removeWhere((_, v) => v.isEmpty || v == NetworkIntent.redacted);
        if (found.isNotEmpty) {
          await SecretVault.store(project, {
            ...await SecretVault.load(project),
            ...found,
          });
        }
      }
      for (final child in value.values) {
        await _protectStructuredSecrets(project, child);
      }
    } else if (value is List) {
      for (final child in value) {
        await _protectStructuredSecrets(project, child);
      }
    }
  }

  /// Remove one conversation's transcript FROM a turn onward, in place.
  ///
  /// "Answer again" and "Edit and resend" both rewrite history: the turn
  /// they start from and everything after it are gone. Cutting only the
  /// screen copies would leave the rows in SQLite, and the next reload
  /// would grow the abandoned branch straight back.
  ///
  /// The anchor is the row id when the caller knows it (a turn read back
  /// from the store carries its id); a turn created this session does not,
  /// so it is matched by the exact (createdAt, role, text) that was written
  /// to its row - and if that is somehow ambiguous, the EARLIEST match wins,
  /// so the deletion always covers at least what the screen removed and
  /// never leaves rows behind it. Fail-closed on purpose:
  ///
  ///  * an empty [conversation] deletes nothing - an unnamed "all" is how
  ///    one chat's Clear once wiped every transcript;
  ///  * a [fromId] that is not a row OF this conversation deletes nothing,
  ///    or `id >= ?` would cut into whatever was logged after it;
  ///  * an anchor that matches no row deletes nothing: a truncation that
  ///    cannot find its place must not become a wipe.
  ///
  /// Returns the number of rows removed, so callers and tests can tell a
  /// truncation from a no-op.
  ///
  /// The change log is deliberately left alone. A `changes` row records an
  /// edit that was really made to a device, keyed by its own actionId - it
  /// has no link to a chat row, and discarding a branch of the conversation
  /// does not un-configure what that branch already applied.
  Future<int> deleteChatFrom(
    String conversation, {
    int? fromId,
    String fromCreatedAt = '',
    String fromRole = '',
    String fromText = '',
  }) async {
    final db = _active;
    if (db == null) return 0;
    final name = conversation.trim();
    if (name.isEmpty) return 0;
    final int anchor;
    if (fromId != null) {
      final own = await db.query(
        'chat',
        columns: ['id'],
        where: 'id = ? AND conversation = ?',
        whereArgs: [fromId, name],
        limit: 1,
      );
      if (own.isEmpty) return 0;
      anchor = fromId;
    } else {
      final rows = await db.query(
        'chat',
        columns: ['id'],
        where: 'conversation = ? AND createdAt = ? AND role = ? AND text = ?',
        whereArgs: [
          name,
          fromCreatedAt,
          fromRole,
          StoredPrivacy.redact(fromText),
        ],
        orderBy: 'id ASC',
        limit: 1,
      );
      if (rows.isEmpty) return 0;
      anchor = (rows.first['id'] as num).toInt();
    }
    final removed = await db.delete(
      'chat',
      where: 'conversation = ? AND id >= ?',
      whereArgs: [name, anchor],
    );
    notifyListeners();
    return removed;
  }

  /// Oldest first, so the list reads like a conversation.
  Future<List<ChatMessage>> recentChat({
    int limit = 5000,
    String conversation = '',
  }) async {
    final db = _active;
    if (db == null) return const [];
    final name = conversation.trim();
    final rows = await db.query(
      'chat',
      where: name.isEmpty ? null : 'conversation = ?',
      whereArgs: name.isEmpty ? null : [name],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.reversed.map(ChatMessage.fromMap).toList();
  }

  /// Every conversation that has at least one message, newest first.
  ///
  /// This is what the sidebar lists. The title is the stored one when the
  /// conversation has been named (generated or renamed) and the first thing
  /// the user said otherwise, because that is what a person recognises a chat
  /// by. [query] filters by title AND message text, so searching finds a chat
  /// by a device name mentioned three turns in, not only by its title.
  Future<List<Map<String, dynamic>>> conversations({
    int limit = 200,
    String query = '',
  }) async {
    final db = _active;
    if (db == null) return const [];
    final q = query.trim();
    // One query for the whole list: the stored title/project/summary join
    // 1:1 on the conversations primary key, and the first user message is
    // the row at MIN(id) among the conversation's non-empty user turns,
    // joined back on the chat primary key. This replaces three correlated
    // subqueries plus one round-trip per unnamed conversation (up to
    // [limit] sequential queries on every sidebar refresh/search).
    final rows = await db.rawQuery(
      'SELECT c.conversation AS id, COUNT(*) AS messages, MAX(c.id) AS lastId, '
      'MAX(c.createdAt) AS updatedAt, '
      'v.title AS storedTitle, v.project AS project, v.summary AS summary, '
      'firstMsg.text AS firstText '
      'FROM chat c '
      'LEFT JOIN conversations v ON v.id = c.conversation '
      'LEFT JOIN chat firstMsg ON firstMsg.id = ('
      '  SELECT MIN(f.id) FROM chat f '
      "  WHERE f.conversation = c.conversation AND f.role = 'user' "
      "  AND f.text != ''"
      ') '
      '${q.isEmpty ? '' : 'WHERE c.conversation IN ('
                'SELECT conversation FROM chat WHERE text LIKE ? '
                'UNION SELECT id FROM conversations WHERE title LIKE ?) '}'
      'GROUP BY c.conversation, v.title, v.project, v.summary, firstMsg.text '
      'ORDER BY lastId DESC LIMIT ?',
      q.isEmpty ? [limit] : ['%$q%', '%$q%', limit],
    );
    final out = <Map<String, dynamic>>[];
    for (final row in rows) {
      // The column is aliased to `id` above; the group key is the
      // conversation name.
      final id = (row['id'] ?? 'default').toString();
      final stored = (row['storedTitle'] ?? '').toString().trim();
      var title = stored;
      if (title.isEmpty) {
        final raw = (row['firstText'] ?? '').toString();
        title = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      }
      final updatedAt = (row['updatedAt'] ?? '').toString();
      out.add({
        'id': id,
        'messages': (row['messages'] as num?)?.toInt() ?? 0,
        'updatedAt': updatedAt,
        'project': (row['project'] ?? '').toString(),
        'summary': (row['summary'] ?? '').toString(),
        'title': title.isEmpty
            ? 'New chat'
            : (title.length <= 60 ? title : '${title.substring(0, 60)}...'),
        // A timestamp the sidebar can group on without parsing strings in the
        // widget tree (SQLite stores MAX(createdAt) as the ISO text above).
        'at': DateTime.tryParse(updatedAt)?.millisecondsSinceEpoch ?? 0,
      });
    }
    return out;
  }

  /// Create the conversation record if it is not there yet, and keep its
  /// project link current. Cheap and idempotent: called on every send.
  Future<void> ensureConversation(
    String id, {
    String project = '',
    String title = '',
  }) async {
    if (_active == null) return;
    final name = id.trim().isEmpty ? 'default' : id.trim();
    title = NetworkIntent.redactSecrets(title);
    final now = DateTime.now().toIso8601String();
    final existing = await _active!.query(
      'conversations',
      columns: ['id', 'title', 'project'],
      where: 'id = ?',
      whereArgs: [name],
      limit: 1,
    );
    if (existing.isEmpty) {
      await _active!.insert('conversations', {
        'id': name,
        'title': title,
        'project': project,
        'createdAt': now,
        'updatedAt': now,
      });
    } else {
      await _active!.update(
        'conversations',
        {
          'updatedAt': now,
          if (project.isNotEmpty) 'project': project,
          // An explicit title only fills a blank one; a rename is never
          // overwritten by a later generated title.
          if (title.isNotEmpty &&
              (existing.first['title'] ?? '').toString().isEmpty)
            'title': title,
        },
        where: 'id = ?',
        whereArgs: [name],
      );
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>?> conversationMeta(String id) async {
    final db = _active;
    if (db == null) return null;
    final rows = await db.query(
      'conversations',
      where: 'id = ?',
      whereArgs: [id.trim().isEmpty ? 'default' : id.trim()],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// Rename a conversation. An empty title clears the stored one, so the
  /// sidebar falls back to the first message again.
  Future<void> renameConversation(String id, String title) async {
    if (_active == null) return;
    final name = id.trim().isEmpty ? 'default' : id.trim();
    await ensureConversation(name);
    await _active!.update(
      'conversations',
      {
        'title': NetworkIntent.redactSecrets(title.trim()),
        'updatedAt': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [name],
    );
    notifyListeners();
  }

  /// The compacted summary of the turns that no longer fit, kept so the app
  /// never has to summarize a summary.
  Future<void> setConversationSummary(
    String id,
    String summary, {
    int upToId = 0,
  }) async {
    if (_active == null) return;
    final name = id.trim().isEmpty ? 'default' : id.trim();
    await ensureConversation(name);
    await _active!.update(
      'conversations',
      {
        'summary': NetworkIntent.redactSecrets(summary),
        'summaryUpToId': upToId,
      },
      where: 'id = ?',
      whereArgs: [name],
    );
  }

  Future<String> conversationSummary(String id) async {
    final meta = await conversationMeta(id);
    return (meta?['summary'] ?? '').toString();
  }

  /// The structured session state (layer 2) for a conversation.
  Future<void> setSessionState(String id, String stateJson) async {
    final db = _active;
    if (db == null) return;
    final name = id.trim().isEmpty ? 'default' : id.trim();
    await _protectText(name, stateJson);
    await _protectStructuredSecrets(name, stateJson);
    await ensureConversation(name);
    final safe = StoredPrivacy.redact(stateJson, 'stateJson');
    await db.transaction((tx) async {
      final updated = await tx.update(
        'conversations',
        {'stateJson': safe},
        where: 'id = ?',
        whereArgs: [name],
      );
      if (updated != 1) {
        throw StateError('The selected conversation state was not saved.');
      }
      if (safe is String) await _recordInventoryAudit(tx, name, safe);
    });
  }

  /// Bind the two real revisions to the committing user turn. A stale outcome,
  /// a pending preview or an unlinked old checkpoint is not evidence.
  static Future<void> _recordInventoryAudit(
    DatabaseExecutor db,
    String chatId,
    String stateJson,
  ) async {
    if (!stateJson.contains('requestOutcomeTurnCreatedAt')) return;
    try {
      final saved = SessionState.decode(stateJson);
      final ts = saved.requestOutcomeTurnCreatedAt;
      if (ts.isEmpty || saved.requestOutcomeJson.isEmpty) return;
      final outcome = jsonDecode(saved.requestOutcomeJson);
      if (outcome is! Map ||
          outcome['disposition'] != 'commit' ||
          outcome['candidatePlan'] is! Map) {
        return;
      }
      final rows = await db.rawQuery(
        '''
SELECT c.id, c.text, p.stateJson AS prior FROM chat c
JOIN chat_plan_checkpoint p ON p.messageId=c.id AND p.conversation=c.conversation
LEFT JOIN chat_inventory_audit a ON a.messageId=c.id
WHERE c.conversation=? AND c.role='user' AND c.createdAt=? AND a.messageId IS NULL
''',
        [chatId, ts],
      );
      if (rows.length != 1) return;
      final row = rows.single;
      final draft = CountedAddition.previewDraft(row['text'] as String);
      final interpretation = outcome['interpretation'];
      final ops = interpretation is Map ? interpretation['operations'] : null;
      final typedAddOnly =
          ops is List &&
          ops.isNotEmpty &&
          ops.every((op) => op is Map && op['kind'] == 'addDevices');
      if (!typedAddOnly && (draft?.kind == null || draft?.count == null)) {
        return;
      }
      final before = LocalPlanDiff.decodePlan(
        SessionState.decode(row['prior'] as String).intentJson,
      );
      final after = LocalPlanDiff.decodePlan(saved.intentJson);
      if (before == null || after == null) return;
      final candidate = NetworkIntent.fromJson(
        Map<String, dynamic>.from(outcome['candidatePlan'] as Map),
      );
      if (candidate.buildRevision != after.buildRevision) return;
      final next = after.nodes.map((n) => n.name.toLowerCase()).toSet();
      final removed = before.nodes
          .where((n) => !next.contains(n.name.toLowerCase()))
          .length;
      await db.insert('chat_inventory_audit', {
        'messageId': row['id'],
        'removedCount': removed,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } on FormatException {
      // Legacy/malformed sessions are not typed revision evidence.
    } on TypeError {
      // Reject invalid imported shapes, never fabricate a finding.
    }
  }

  Future<String> sessionStateJson(String id) async {
    final meta = await conversationMeta(id);
    return (meta?['stateJson'] ?? '{}').toString();
  }

  // --- exact change log ---------------------------------------------------
  // Network edits are recorded as structured transactions, not as prose in
  // the transcript. "Undo the change you made to Router1" then has ONE
  // correct answer that can be looked up, instead of a model guessing which
  // value it typed earlier.

  Future<int> logChange({
    required String conversation,
    required String device,
    required String field,
    required String oldValue,
    required String newValue,
    String interface = '',
    String source = '',
  }) async {
    if (_active == null) return -1;
    final id = await _active!.insert('changes', {
      'conversation': conversation.trim().isEmpty
          ? 'default'
          : conversation.trim(),
      'device': device,
      'interface': interface,
      'field': field,
      'oldValue': oldValue,
      'newValue': newValue,
      'source': source,
      'createdAt': DateTime.now().toIso8601String(),
    });
    notifyListeners();
    return id;
  }

  /// Newest first. [device] narrows it to one device, which is what
  /// "undo the change to Router1" asks for.
  Future<List<Map<String, dynamic>>> recentChanges({
    String conversation = '',
    String device = '',
    int limit = 50,
  }) async {
    final db = _active;
    if (db == null) return const [];
    final clauses = <String>[];
    final args = <Object?>[];
    final name = conversation.trim();
    if (name.isNotEmpty) {
      clauses.add('conversation = ?');
      args.add(name);
    }
    if (device.trim().isNotEmpty) {
      clauses.add('lower(device) = ?');
      args.add(device.trim().toLowerCase());
    }
    final rows = await db.query(
      'changes',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: clauses.isEmpty ? null : args,
      orderBy: 'actionId DESC',
      limit: limit,
    );
    return rows;
  }

  /// The change an "undo that" is about: the newest one, optionally for one
  /// device, that has not already been undone.
  Future<Map<String, dynamic>?> lastChange({
    String conversation = '',
    String device = '',
  }) async {
    final rows = await recentChanges(
      conversation: conversation,
      device: device,
      limit: 20,
    );
    for (final row in rows) {
      if ((row['undoneAt'] ?? '').toString().isEmpty) return row;
    }
    return null;
  }

  Future<void> markChangeUndone(int actionId) async {
    if (_active == null) return;
    await _active!.update(
      'changes',
      {'undoneAt': DateTime.now().toIso8601String()},
      where: 'actionId = ?',
      whereArgs: [actionId],
    );
    notifyListeners();
  }

  /// Chat inserts since the last prune. The prune is a whole-table
  /// `NOT IN (SELECT ... LIMIT retention)` delete; running it on every
  /// insert made each message pay for scanning the retained tail. Throttled
  /// to at most one prune per [_chatPruneInterval] inserts, the table can
  /// overshoot [chatRetention] by at most that many rows between prunes and
  /// is cut straight back to the limit when a prune runs - it never deletes
  /// below the limit. Primed at [_chatPruneInterval] - 1 so the first insert
  /// after launch still trims a store that was left over the limit.
  static const _chatPruneInterval = 50;
  int _chatInsertsSincePrune = _chatPruneInterval - 1;

  Future<void> _pruneChat() async {
    if (++_chatInsertsSincePrune < _chatPruneInterval) return;
    _chatInsertsSincePrune = 0;
    await _active!.rawDelete(
      'DELETE FROM chat WHERE id NOT IN '
      '(SELECT id FROM chat ORDER BY id DESC LIMIT ?)',
      [chatRetention],
    );
  }

  /// Delete one conversation, or every conversation when none is named.
  ///
  /// Deleting a chat takes everything that belongs to it: the transcript, the
  /// title/summary/state record, and its change log. Leaving the change log
  /// behind would let a later "undo that" reach for an edit from a chat the
  /// user deleted.
  Future<void> clearChat({String conversation = ''}) async {
    final name = conversation.trim();
    await _active!.delete(
      'chat',
      where: name.isEmpty ? null : 'conversation = ?',
      whereArgs: name.isEmpty ? null : [name],
    );
    await _active!.delete(
      'conversations',
      where: name.isEmpty ? null : 'id = ?',
      whereArgs: name.isEmpty ? null : [name],
    );
    await _active!.delete(
      'changes',
      where: name.isEmpty ? null : 'conversation = ?',
      whereArgs: name.isEmpty ? null : [name],
    );
    notifyListeners();
  }

  Future<void> clearAll() async {
    await _active!.delete('builds');
    await _active!.delete('attempts');
    await _active!.delete('rules');
    await _active!.delete('prefs');
    await _active!.delete('chat');
    await _active!.delete('conversations');
    await _active!.delete('changes');
    await _active!.delete('phrasing');
    await _active!.delete('environment_profile');
    await _active!.delete('clarification_answer');
    await _active!.delete('knowledge_concept');
    await _active!.delete('learned_answer');
    PhrasingMemoryService.clearIndex();
    notifyListeners();
  }

  /// Summaries for prompt injection.
  static List<String> summaries(List<BuildRecord> builds) => builds
      .map(
        (b) =>
            '${b.projectName} [${b.target}] ${b.status.toUpperCase()}: ${b.instruction} ${b.fix != null ? "fix=${b.fix}" : ""}',
      )
      .toList();

  static List<String> attemptSummaries(List<BuildAttempt> attempts) => attempts
      .map(
        (a) =>
            '${a.projectName} [${a.target}] ${a.status}: '
            '${a.failureKind ?? "no failure"}'
            '${a.failureDetail == null ? "" : " detail=${a.failureDetail}"}'
            '${a.correction == null ? "" : " correction=${a.correction}"}',
      )
      .toList();

  /// Distill a correction into a reusable rule (offline heuristic v1).
  static String distillRule({
    required NetworkIntent intent,
    required String userFix,
  }) {
    final t = userFix.trim();
    if (t.isEmpty) return '';
    // Keep it short + target-scoped.
    return 'Prefer user correction for ${intent.projectName} [${intent.routing}]: $t'
        .trim();
  }
}
