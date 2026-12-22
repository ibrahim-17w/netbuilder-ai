import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_diagnostics.dart';
import 'app_version.dart';
import 'memory_service.dart';
import 'misparse_ledger.dart';
import 'pkt_build_job_service.dart';
import 'stored_privacy.dart';

/// One self-contained, local-only training export.
///
/// The file is a single JSON document so it can be moved by any means the user
/// already has (email, USB, chat, cloud drive) without a server, a new
/// dependency or a proprietary container. Binary attachments and generated
/// files are embedded as base64 with a SHA-256 hash, and every path written by
/// the app is rewritten to the path inside this document so the export does
/// not carry the sender's home directory.
class ChatExportResult {
  final Uint8List bytes;
  final String fileName;
  final int conversations;
  final int messages;
  final int files;
  final int omitted;

  const ChatExportResult({
    required this.bytes,
    required this.fileName,
    required this.conversations,
    required this.messages,
    required this.files,
    required this.omitted,
  });
}

class ChatExportService {
  ChatExportService._();

  static const format = 'netbuilder-training-export';
  static const version = 2;

  /// A single attachment larger than this is listed as omitted instead of
  /// making the whole export fail. Chat images and generated .pkt saves are
  /// normally far below it.
  static const defaultMaxFileBytes = 20 * 1024 * 1024;

  /// The whole embedded-file budget. The JSON text is larger than this because
  /// of base64, so the cap is deliberately below what a phone can comfortably
  /// hold in memory.
  static const defaultMaxTotalFileBytes = 80 * 1024 * 1024;

  static const _maxFiles = 200;
  static const _allowedExtensions = {
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
    '.gif',
    '.pkt',
    '.json',
    '.txt',
    '.md',
    '.xml',
    '.cfg',
    '.conf',
  };

  /// Build the export from the real local store and the app's own file areas.
  static Future<ChatExportResult> export({
    required MemoryService memory,
    PktBuildJobService? buildJobs,
    Directory? documents,
    Future<String> Function()? diagnostics,
  }) async {
    final memoryText = await memory.exportJson();
    final memoryMap = Map<String, dynamic>.from(jsonDecode(memoryText) as Map);
    final open = await memory.openQuestions(limit: 200);
    final jobs = buildJobs ?? PktBuildJobService.instance;
    await jobs.loadHistory();
    final docs = documents ?? await getApplicationDocumentsDirectory();
    final log = await (diagnostics ?? AppDiagnostics.instance.exportText)();
    return buildBundle(
      memory: memoryMap,
      buildJobs: [for (final entry in jobs.history) entry.toJson()],
      openQuestions: [
        for (final question in open)
          {
            'question': question.question,
            'hits': question.hits,
            'lastSeenAt': question.lastSeenAt,
          },
      ],
      documents: docs,
      appLog: log,
      appVersion: AppVersion.full,
      platform: Platform.operatingSystem,
      platformVersion: Platform.operatingSystemVersion,
    );
  }

  /// The pure part, so the format can be tested without a database, a plugin
  /// or a real documents directory.
  static ChatExportResult buildBundle({
    required Map<String, dynamic> memory,
    List<Map<String, dynamic>> buildJobs = const [],
    List<Map<String, dynamic>> openQuestions = const [],
    required Directory documents,
    String appLog = '',
    String appVersion = '',
    String platform = '',
    String platformVersion = '',
    DateTime? now,
    int maxFileBytes = defaultMaxFileBytes,
    int maxTotalFileBytes = defaultMaxTotalFileBytes,
  }) {
    final exportedAt = now ?? DateTime.now();
    final files = <_ExportFile>[];
    final omitted = <Map<String, dynamic>>[];
    final takenNames = <String>{};
    final seenPaths = <String>{};
    final pathMap = <String, String>{};
    var totalBytes = 0;

    String normalized(String path) {
      try {
        return p.normalize(p.absolute(path));
      } catch (_) {
        return path;
      }
    }

    String keyOf(String path) {
      final value = normalized(path);
      return Platform.isWindows ? value.toLowerCase() : value;
    }

    void omit(String path, int size, String reason) {
      // Keep the absolute path out of the exported database even when the
      // file itself is too large to embed. The manifest still names it, so a
      // reader can tell what was left out.
      pathMap[normalized(path)] = _uniqueName(
        kind: 'omitted',
        original: p.basename(path),
        taken: takenNames,
      );
      omitted.add({'name': p.basename(path), 'bytes': size, 'reason': reason});
    }

    void addFile(String path, String kind) {
      if (path.trim().isEmpty) return;
      final file = File(path);
      if (!file.existsSync()) return;
      final extension = p.extension(file.path).toLowerCase();
      if (!_allowedExtensions.contains(extension)) return;
      final key = keyOf(file.path);
      if (!seenPaths.add(key)) return;
      int size;
      try {
        size = file.lengthSync();
      } catch (_) {
        return;
      }
      if (size <= 0) return;
      if (size > maxFileBytes) {
        omit(file.path, size, 'larger than the per-file limit');
        return;
      }
      if (files.length >= _maxFiles) {
        omit(file.path, size, 'file-count limit reached');
        return;
      }
      if (totalBytes + size > maxTotalFileBytes) {
        omit(file.path, size, 'total file-size budget reached');
        return;
      }
      Uint8List bytes;
      try {
        bytes = file.readAsBytesSync();
      } catch (_) {
        omit(file.path, size, 'could not be read');
        return;
      }
      final archiveName = _uniqueName(
        kind: kind,
        original: p.basename(file.path),
        taken: takenNames,
      );
      files.add(_ExportFile(archiveName, kind, bytes));
      pathMap[normalized(file.path)] = archiveName;
      totalBytes += bytes.length;
    }

    // 1. Every attachment referenced by a chat turn.
    final chatRows = _rows(memory['chat']);
    for (final row in chatRows) {
      for (final image in _rows(row['images'])) {
        addFile('${image['path'] ?? ''}', 'chat');
      }
    }

    // 2. Generated files the app remembers, including the companion manifest
    // that distinguishes a generated save from a hand-made one.
    for (final job in buildJobs) {
      final filePath = '${job['filePath'] ?? ''}'.trim();
      final savedLocation = '${job['savedLocation'] ?? ''}'.trim();
      addFile(filePath, 'generated');
      addFile(savedLocation, 'generated');
      if (filePath.isNotEmpty) {
        addFile('$filePath.netbuilder.json', 'generated');
      }
    }

    // 3. Files still sitting in the app's own working areas. This is the part
    // that catches a generated .pkt or chat screenshot the history has not
    // referenced (for example, a build whose row was dismissed).
    final appFolders = [
      Directory(p.join(documents.path, 'netbuilder', 'chat')),
      Directory(p.join(documents.path, 'pkt')),
    ];
    for (final folder in appFolders) {
      if (!folder.existsSync()) continue;
      final kind = folder.path.endsWith(p.join('netbuilder', 'chat'))
          ? 'chat'
          : 'generated';
      try {
        for (final entity in folder.listSync(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File) addFile(entity.path, kind);
        }
      } catch (_) {
        // One unreadable folder must not lose the rest of the export.
      }
    }

    // 4. Paths inside the database are rewritten to the export's own names.
    // This keeps a chat image or build history entry useful without exposing
    // the sender's absolute file layout.
    dynamic rewrite(dynamic value) {
      if (value is String) {
        return pathMap[normalized(value)] ?? value;
      }
      if (value is Map) {
        return {
          for (final entry in value.entries) entry.key: rewrite(entry.value),
        };
      }
      if (value is List) return [for (final item in value) rewrite(item)];
      return value;
    }

    final rewrittenAll = Map<String, dynamic>.from(rewrite(memory) as Map);
    // The misparse ledger lives in `prefs`, and prefs as a whole stay on the
    // device (they can carry a home-directory path). The ledger is the most
    // valuable training signal the app has - the user's own corrections - so
    // it is lifted out before prefs are dropped, under its own section.
    final rawPrefs = rewrittenAll['prefs'];
    final prefsMap = rawPrefs is Map
        ? Map<String, dynamic>.from(rawPrefs)
        : const <String, dynamic>{};
    final rewrittenMemory = Map<String, dynamic>.from(rewrittenAll)
      // Local preferences (theme, output folder, last selection) are not part
      // of what the app was asked to do, and they can carry a home-directory
      // path. They stay on the device; the rest of the record travels.
      ..remove('prefs');
    final rewrittenJobs = [
      for (final job in buildJobs)
        // Build history is stored outside the memory database, so it gets the
        // same redaction pass rather than being trusted because it is local.
        Map<String, dynamic>.from(StoredPrivacy.redact(rewrite(job)) as Map),
    ];

    // --- the learning record -------------------------------------------------
    // The misparse ledger: wording, what the app made of it, what the user
    // meant. Parsed from its pref blob (a string) or an already-decoded map.
    final misparseEntries = <Map<String, dynamic>>[];
    var misparseTurns = 0;
    final rawLedger = prefsMap['misparse_ledger'];
    Object? ledger = rawLedger;
    if (rawLedger is String && rawLedger.trim().isNotEmpty) {
      try {
        ledger = jsonDecode(rawLedger);
      } catch (_) {
        ledger = null;
      }
    }
    if (ledger is Map) {
      misparseTurns = (ledger['turns'] as num?)?.toInt() ?? 0;
      for (final item in ledger['entries'] as List? ?? const []) {
        if (item is Map) {
          misparseEntries.add(Map<String, dynamic>.from(item));
        }
      }
    }
    final misparseStats = MisparseLedger.stats([
      for (final entry in misparseEntries) MisparseEntry.fromMap(entry),
    ]);

    // One agent-facing worklist. Everything here is something the app got
    // wrong and the user had to work around; the transcripts below are the
    // evidence for each row.
    final findings = <Map<String, dynamic>>[];
    for (final entry in misparseEntries) {
      final status = '${entry['status'] ?? ''}';
      if (status != 'proposed' && status != 'taught') continue;
      findings.add({
        'kind': 'misparse',
        'priority': status == 'proposed' ? 'review' : 'learned',
        'wording': entry['original'],
        'understoodAs': entry['understood'],
        'userMeant': entry['corrected'],
        'slot': entry['slot'],
        'count': entry['count'],
      });
    }
    for (final question in openQuestions) {
      findings.add({
        'kind': 'unanswered-question',
        'priority': 'corpus-gap',
        'question': question['question'],
        'hits': question['hits'],
      });
    }
    for (final attempt in _rows(rewrittenMemory['attempts'])) {
      final failure = '${attempt['failureKind'] ?? ''}'.trim();
      if (failure.isEmpty) continue;
      findings.add({
        'kind': 'build-failure',
        'priority': 'fix',
        'project': attempt['projectName'],
        'instruction': attempt['instruction'],
        'failureKind': failure,
        if ('${attempt['failureDetail'] ?? ''}'.trim().isNotEmpty)
          'failureDetail': attempt['failureDetail'],
        if ('${attempt['correction'] ?? ''}'.trim().isNotEmpty)
          'correction': attempt['correction'],
      });
    }

    final conversations = _rows(rewrittenMemory['conversations']);
    final conversationById = {
      for (final row in conversations) '${row['id'] ?? ''}': row,
    };
    final training = <Map<String, dynamic>>[];
    for (final row in _rows(rewrittenMemory['chat'])) {
      final conversation = '${row['conversation'] ?? ''}';
      final meta = conversationById[conversation] ?? const <String, dynamic>{};
      training.add({
        'conversation': conversation,
        'title': '${meta['title'] ?? ''}',
        'project': '${meta['project'] ?? ''}',
        'role': '${row['role'] ?? ''}',
        'text': '${row['text'] ?? ''}',
        if (row['auditRemovedCount'] is int)
          'auditRemovedCount': row['auditRemovedCount'],
        'createdAt': '${row['createdAt'] ?? ''}',
        if ('${row['source'] ?? ''}'.trim().isNotEmpty)
          'source': '${row['source']}',
        if (_rows(row['images']).isNotEmpty) 'images': row['images'],
        if (_rows(row['actions']).isNotEmpty) 'actions': row['actions'],
        if (row['executed'] is List && (row['executed'] as List).isNotEmpty)
          'executed': row['executed'],
      });
    }

    // The flat `training` rows are one turn per entry: right for fine-tuning,
    // hard to read. `transcripts` groups the same turns by conversation and
    // `transcriptText` renders them as one readable document, which is what
    // someone opening the export is actually looking for.
    final byConversation = <String, List<Map<String, dynamic>>>{};
    for (final row in training) {
      byConversation
          .putIfAbsent('${row['conversation'] ?? ''}', () => [])
          .add(row);
    }
    final transcripts = <Map<String, dynamic>>[];
    final readable = StringBuffer()
      ..writeln('NetBuilder training export')
      ..writeln('Exported: ${exportedAt.toUtc().toIso8601String()}')
      ..writeln();
    for (final conversation in conversations) {
      final id = '${conversation['id'] ?? ''}';
      final title = '${conversation['title'] ?? ''}'.trim().isEmpty
          ? '(untitled)'
          : '${conversation['title']}';
      final messages = <Map<String, dynamic>>[
        for (final row in byConversation[id] ?? const <Map<String, dynamic>>[])
          {
            'role': '${row['role'] ?? ''}',
            'text': '${row['text'] ?? ''}',
            if (row['auditRemovedCount'] is int)
              'auditRemovedCount': row['auditRemovedCount'],
            'createdAt': '${row['createdAt'] ?? ''}',
            if ('${row['source'] ?? ''}'.trim().isNotEmpty)
              'source': '${row['source']}',
            if (_rows(row['images']).isNotEmpty) 'images': row['images'],
            if (_rows(row['actions']).isNotEmpty) 'actions': row['actions'],
          },
      ];
      for (var i = 0; i < messages.length; i++) {
        final turn = messages[i];
        final removed = turn['auditRemovedCount'];
        if (turn['role'] == 'user' && removed is int && removed > 0) {
          findings.add({
            'kind': 'unexpected-inventory-removal',
            'priority': 'review',
            'evidence': 'committed-revisions',
            'conversation': id,
            'userMessageIndex': i,
            'removedCount': removed,
          });
        }
      }
      // Older app versions could silently replace a topology on a plain
      // additive turn. The signaled delta is evidence worth review, not
      // proof of what the user intended. Do not copy any text into findings.
      for (var i = 1; i < messages.length; i++) {
        final previous = messages[i - 1];
        final answer = messages[i];
        if (previous['role'] != 'user' ||
            answer['role'] != 'model' ||
            previous['auditRemovedCount'] is int) {
          continue;
        }
        final additive = RegExp(
          r'^(?:ad|add)\s+\d+\s+(?:pcs?|computers?|routers?|switch(?:es)?|servers?)\s*[.!?]?$',
          caseSensitive: false,
        ).hasMatch('${previous['text']}'.trim());
        final delta = RegExp(
          r"(?:here's what changed|since last time):[^\n]*-\d+\s+(?:routers?|switch(?:es)?|pcs?|servers?)\b",
          caseSensitive: false,
        ).hasMatch('${answer['text']}');
        if (additive && delta) {
          findings.add({
            'kind': 'unexpected-inventory-removal',
            'priority': 'review',
            'conversation': id,
            'userMessageIndex': i - 1,
            'replyMessageIndex': i,
          });
        }
      }
      transcripts.add({
        'id': id,
        'title': title,
        'project': '${conversation['project'] ?? ''}',
        'createdAt': '${conversation['createdAt'] ?? ''}',
        'updatedAt': '${conversation['updatedAt'] ?? ''}',
        'messageCount': messages.length,
        'messages': messages,
      });
      readable
        ..writeln('## $title${id.isEmpty ? '' : ' ($id)'}')
        ..writeln('${messages.length} messages')
        ..writeln();
      for (final message in messages) {
        final who = message['role'] == 'user' ? 'You' : 'NetBuilder';
        readable
          ..writeln('$who: ${message['text']}')
          ..writeln();
      }
    }
    // The readable copy is a convenience, not the record: cap it so a very
    // long history cannot dominate the file, and say where the rest is.
    final readableText = readable.toString();
    final transcriptText = readableText.length <= 200000
        ? readableText
        : '${readableText.substring(0, 200000)}\n\n... (truncated; the '
              'complete turns are in transcripts)';

    final summary = {
      'conversations': [
        for (final transcript in transcripts)
          {
            'id': transcript['id'],
            'title': transcript['title'],
            'project': transcript['project'],
            'messages': transcript['messageCount'],
            'firstUserMessage': _firstUserMessage(transcript),
            'lastMessageAt': _lastMessageAt(transcript),
          },
      ],
      'builds': _rows(rewrittenMemory['builds']).length,
      'rules': _rows(rewrittenMemory['rules']).length,
      'learnedAnswers': _rows(rewrittenMemory['learnedAnswers']).length,
      'concepts': _rows(rewrittenMemory['concepts']).length,
      'files': files.length,
      'omitted': omitted.length,
      'misparseEntries': misparseEntries.length,
      'findings': findings.length,
    };

    final fileEntries = [
      for (final file in files)
        {
          'path': file.path,
          'kind': file.kind,
          'name': p.basename(file.path),
          'bytes': file.bytes.length,
          'sha256': sha256.convert(file.bytes).toString(),
          'data': base64Encode(file.bytes),
        },
    ];

    final document = <String, dynamic>{
      'format': format,
      'version': version,
      'exportedAt': exportedAt.toUtc().toIso8601String(),
      'app': {
        'version': appVersion,
        'platform': platform,
        'platformVersion': platformVersion,
      },
      'privacy': {
        'localOnly': true,
        'secrets':
            'API keys, passwords and secure-storage values are excluded. '
            'The app redacts credentials in its text fields before this '
            'document is assembled.',
        'review':
            'Review this file before sharing it. Chats can contain network '
            'details, and generated .pkt files can contain lab credentials.',
      },
      'counts': {
        'conversations': conversations.length,
        'messages': training.length,
        'files': files.length,
        'omitted': omitted.length,
      },
      'readme':
          'Start with "findings": one row per issue the app got wrong and the '
          'user worked around (misparses, unanswered questions, failed '
          'builds), each with the wording that caused it. Then '
          '"transcriptText": every conversation as readable "You:" / '
          '"NetBuilder:" lines. "transcripts" is the same turns grouped per '
          'conversation, and "summary" is the one-line index. "training" is '
          'one flat turn per entry for fine-tuning. "misparse" is the '
          'user-labelled correction ledger with its convergence stats. '
          '"memory" is the raw app record (conversations, builds, rules, '
          'learned answers, concepts, environment profile). "openQuestions" '
          'are questions waiting in the learning queue. "buildJobs" records '
          'generated files and their status. "files" embeds attachments and '
          'generated files as base64 with SHA-256 checksums; "omitted" lists '
          'anything the size limits left out. "schema" names every field. '
          'Nothing here was uploaded.',
      'schema': {
        'startHere':
            'findings, then transcriptText, then transcripts. The rest is raw data.',
        'fields': const [
          {
            'key': 'findings',
            'what':
                'One row per issue: misparse (wording, what was understood, '
                'what the user meant), unanswered-question (a corpus gap) and '
                'build-failure (with the correction when one was recorded).',
          },
          {
            'key': 'misparse',
            'what':
                'The correction ledger: turns parsed, convergence stats and '
                'every entry the user labelled by fixing a parse.',
          },
          {
            'key': 'transcriptText',
            'what':
                'All conversations as one readable document with You: and '
                'NetBuilder: lines.',
          },
          {
            'key': 'transcripts',
            'what':
                'One entry per conversation: title, project, dates and its '
                'messages in order.',
          },
          {
            'key': 'summary',
            'what':
                'Conversation index (message counts, first ask, last message) '
                'plus how many builds, rules and learned answers are stored.',
          },
          {
            'key': 'training',
            'what':
                'Flat turns for fine-tuning: conversation, title, role, text, '
                'time and source.',
          },
          {
            'key': 'memory',
            'what':
                'The app\'s own record: conversations, builds, attempts, '
                'changes, rules, phrasing, learned answers, concepts, '
                'clarification answers and environment profile.',
          },
          {
            'key': 'folders',
            'what':
                'Where the work happened: memory.chat holds the turns, '
                'openQuestions the learning queue, buildJobs the generated '
                'files, and files the embedded attachments.',
          },
          {
            'key': 'files',
            'what':
                'Attachments and generated files as base64 with SHA-256 '
                'checksums; omitted lists what the size limits left out.',
          },
        ],
      },
      'summary': summary,
      'findings': findings,
      'misparse': {
        'turns': misparseTurns,
        'stats': misparseStats.toMap(),
        'entries': misparseEntries,
      },
      'transcriptText': transcriptText,
      'transcripts': transcripts,
      'memory': rewrittenMemory,
      'training': training,
      'openQuestions': openQuestions,
      'buildJobs': rewrittenJobs,
      'files': fileEntries,
      'omitted': omitted,
      if (appLog.trim().isNotEmpty) 'appLog': appLog,
    };

    // Pretty-printed, because the file is read by a person before it is read
    // by a trainer: one giant line of JSON is what made the export hard to
    // understand even when every field was present.
    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(document)),
    );
    return ChatExportResult(
      bytes: bytes,
      fileName: suggestedName(exportedAt),
      conversations: conversations.length,
      messages: training.length,
      files: files.length,
      omitted: omitted.length,
    );
  }

  static String suggestedName([DateTime? now]) {
    final at = now ?? DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'netbuilder-training-export-${at.year}-${two(at.month)}-'
        '${two(at.day)}-${two(at.hour)}${two(at.minute)}.json';
  }

  static List<Map<String, dynamic>> _rows(Object? value) => [
    for (final row in value is List ? value : const [])
      if (row is Map) Map<String, dynamic>.from(row),
  ];

  static String _firstUserMessage(Map<String, dynamic> transcript) {
    for (final row in _rows(transcript['messages'])) {
      if ('${row['role'] ?? ''}' == 'user') return '${row['text'] ?? ''}';
    }
    return '';
  }

  static String _lastMessageAt(Map<String, dynamic> transcript) {
    var last = '';
    for (final row in _rows(transcript['messages'])) {
      final at = '${row['createdAt'] ?? ''}';
      if (at.compareTo(last) > 0) last = at;
    }
    return last;
  }

  static String _uniqueName({
    required String kind,
    required String original,
    required Set<String> taken,
  }) {
    final safe = original
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'^\.+'), 'file');
    final folder = switch (kind) {
      'chat' => 'files/chat',
      'generated' => 'files/generated',
      'omitted' => 'files/omitted',
      _ => 'files/other',
    };
    var candidate = '$folder/${safe.isEmpty ? 'file' : safe}';
    var counter = 2;
    while (!taken.add(candidate)) {
      final extension = p.extension(safe);
      final stem = extension.isEmpty
          ? safe
          : safe.substring(0, safe.length - extension.length);
      candidate = '$folder/${stem.isEmpty ? 'file' : stem}-$counter$extension';
      counter++;
    }
    return candidate;
  }
}

class _ExportFile {
  final String path;
  final String kind;
  final Uint8List bytes;

  const _ExportFile(this.path, this.kind, this.bytes);
}
