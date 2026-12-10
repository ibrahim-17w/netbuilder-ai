import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/network_intent.dart';
import 'concept_knowledge.dart';
import 'learned_answers_service.dart';
import 'memory_service.dart';

/// Summary returned by [KnowledgePackService.importPack].
class PackImportSummary {
  final int importedConcepts;
  final int importedAnswers;
  final int importedPhrasings;
  final int skippedConflicts;

  const PackImportSummary({
    required this.importedConcepts,
    required this.importedAnswers,
    required this.importedPhrasings,
    required this.skippedConflicts,
  });
}

/// Checksummed, secret-redacted `.nbpack.json` export and import for
/// user-taught concepts, learned answers, and phrasing rewrites.
class KnowledgePackService {
  const KnowledgePackService._();

  static const int schemaVersion = 1;
  static const int defaultMaxBytes = 5 * 1024 * 1024;

  static Future<String> exportPack(MemoryService mem) async {
    final concepts = await mem.allConcepts();
    final answers = await mem.allLearnedAnswers();
    final phrasings = await mem.allPhrasings();

    final payload = <String, dynamic>{
      'schemaVersion': schemaVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'concepts': [
        for (final c in concepts)
          if (c.status != 'conflict')
            {
              'concept': NetworkIntent.redactSecrets(c.concept),
              'label': NetworkIntent.redactSecrets(c.label),
              'answer': NetworkIntent.redactSecrets(c.answer),
              'summary': NetworkIntent.redactSecrets(c.summary),
              'beginner': NetworkIntent.redactSecrets(c.beginner),
              'example': NetworkIntent.redactSecrets(c.example),
              'source': NetworkIntent.redactSecrets(c.source),
              'origin': c.origin,
              'confirmed': c.verified,
            },
      ],
      'learnedAnswers': [
        for (final a in answers)
          {
            'question': NetworkIntent.redactSecrets('${a['question'] ?? ''}'),
            'answer': NetworkIntent.redactSecrets('${a['answer'] ?? ''}'),
            'source': NetworkIntent.redactSecrets('${a['source'] ?? 'pack'}'),
            'confirmed': ((a['confirmed'] as num?)?.toInt() ?? 0) == 1,
          },
      ],
      'phrasings': [
        for (final p in phrasings)
          {
            'phrasing': NetworkIntent.redactSecrets('${p['phrasing'] ?? ''}'),
            'rewrite': NetworkIntent.redactSecrets('${p['rewrite'] ?? ''}'),
          },
      ],
    };

    final canonical = jsonEncode(payload);
    final digest = sha256.convert(utf8.encode(canonical)).toString();
    return const JsonEncoder.withIndent('  ').convert({
      'schemaVersion': schemaVersion,
      'sha256': digest,
      'payload': payload,
    });
  }

  static Future<PackImportSummary> importPack(
    MemoryService mem,
    String rawJson, {
    int maxBytes = defaultMaxBytes,
  }) async {
    final rawBytes = utf8.encode(rawJson);
    if (rawBytes.length > maxBytes) {
      throw const FormatException('Knowledge pack exceeds 5 MB limit.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (_) {
      throw const FormatException('Invalid JSON knowledge pack.');
    }
    if (decoded is! Map) {
      throw const FormatException('Knowledge pack must be a JSON object.');
    }
    if ((decoded['schemaVersion'] as num?)?.toInt() != schemaVersion) {
      throw const FormatException('Unsupported knowledge pack schemaVersion.');
    }
    final payload = decoded['payload'];
    if (payload is! Map) {
      throw const FormatException('Missing knowledge pack payload.');
    }
    final expectedSha = '${decoded['sha256'] ?? ''}'.trim().toLowerCase();
    final actualSha = sha256
        .convert(utf8.encode(jsonEncode(payload)))
        .toString()
        .toLowerCase();
    if (expectedSha.isEmpty || expectedSha != actualSha) {
      throw const FormatException(
        'Knowledge pack checksum verification failed.',
      );
    }

    var importedConcepts = 0;
    var importedAnswers = 0;
    var importedPhrasings = 0;
    var skippedConflicts = 0;

    final existingConcepts = <String, KnowledgeConcept>{
      for (final c in await mem.allConcepts())
        if (c.status != 'conflict') c.concept: c,
    };
    final existingAnswers = <String, Map<String, dynamic>>{
      for (final a in await mem.allLearnedAnswers())
        '${a['qkey'] ?? LearnedAnswers.keyFor('${a['question'] ?? ''}')}': a,
    };
    final existingPhrasings = <String>{
      for (final p in await mem.allPhrasings()) '${p['phrasing'] ?? ''}',
    };

    final rawPhrasings = payload['phrasings'];
    if (rawPhrasings is List) {
      for (final item in rawPhrasings) {
        if (item is! Map) continue;
        final key = NetworkIntent.redactSecrets(
          '${item['phrasing'] ?? ''}',
        ).trim();
        final rewrite = NetworkIntent.redactSecrets(
          '${item['rewrite'] ?? ''}',
        ).trim();
        if (key.isEmpty || rewrite.isEmpty) continue;
        if (existingPhrasings.contains(key)) {
          skippedConflicts++;
          continue;
        }
        await mem.teachPhrasing(key, rewrite);
        existingPhrasings.add(key);
        importedPhrasings++;
      }
    }

    final rawConcepts = payload['concepts'];
    if (rawConcepts is List) {
      for (final item in rawConcepts) {
        if (item is! Map) continue;
        final name = NetworkIntent.redactSecrets(
          '${item['concept'] ?? ''}',
        ).trim();
        final answer = NetworkIntent.redactSecrets(
          '${item['answer'] ?? ''}',
        ).trim();
        if (name.isEmpty || answer.isEmpty) continue;
        final canonical =
            ConceptKnowledge.canonicalName(name) ?? name.toLowerCase();
        final existing = existingConcepts[canonical];
        if (existing != null &&
            existing.verified &&
            ConceptKnowledge.classifyIncoming(existing, answer) ==
                IncomingDecision.conflicts) {
          skippedConflicts++;
          continue;
        }
        await mem.saveConcept(
          concept: canonical,
          label: NetworkIntent.redactSecrets('${item['label'] ?? name}'),
          answer: answer,
          summary: NetworkIntent.redactSecrets('${item['summary'] ?? ''}'),
          beginner: NetworkIntent.redactSecrets('${item['beginner'] ?? ''}'),
          example: NetworkIntent.redactSecrets('${item['example'] ?? ''}'),
        );
        importedConcepts++;
      }
    }

    final rawAnswers = payload['learnedAnswers'];
    if (rawAnswers is List) {
      for (final item in rawAnswers) {
        if (item is! Map) continue;
        final question = NetworkIntent.redactSecrets(
          '${item['question'] ?? ''}',
        ).trim();
        final answer = NetworkIntent.redactSecrets(
          '${item['answer'] ?? ''}',
        ).trim();
        final source = NetworkIntent.redactSecrets(
          '${item['source'] ?? 'pack'}',
        ).trim();
        final confirmed = item['confirmed'] == true;
        if (question.isEmpty || answer.isEmpty) continue;
        final key = LearnedAnswers.keyFor(question);
        final existing = existingAnswers[key];
        if (existing != null) {
          final isExistingConfirmed =
              ((existing['confirmed'] as num?)?.toInt() ?? 0) == 1;
          if (isExistingConfirmed ||
              '${existing['answer'] ?? ''}'.trim().isNotEmpty) {
            skippedConflicts++;
            continue;
          }
        }
        if (confirmed) {
          await mem.teachOpenQuestion(
            question: question,
            topic: question,
            answer: answer,
          );
        } else {
          await mem.saveLookupAnswer(
            question: question,
            topic: question,
            answer: answer,
            source: source.isEmpty ? 'Knowledge pack' : source,
            sourceUrl: '',
          );
        }
        existingAnswers[key] = {
          'qkey': key,
          'answer': answer,
          'confirmed': confirmed ? 1 : 0,
        };
        importedAnswers++;
      }
    }

    await mem.syncKnowledgeIndex();
    return PackImportSummary(
      importedConcepts: importedConcepts,
      importedAnswers: importedAnswers,
      importedPhrasings: importedPhrasings,
      skippedConflicts: skippedConflicts,
    );
  }
}
