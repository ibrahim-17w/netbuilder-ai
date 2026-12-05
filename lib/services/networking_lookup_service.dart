import 'dart:convert';

import 'package:http/http.dart' as http;

import 'privacy_search_service.dart';
import 'scope_gate.dart';

/// What one scoped web lookup found, with its source.
class LookupResult {
  final String title;
  final String text;
  final String sourceLabel;
  final String sourceUrl;

  /// The exact redacted text that was sent. Shown in the reply so the user
  /// can see what left the device.
  final String query;

  const LookupResult({
    required this.title,
    required this.text,
    required this.sourceLabel,
    required this.sourceUrl,
    required this.query,
  });
}

/// A fetch seam for tests: one URI in, the body out (null on failure).
typedef LookupFetcher = Future<String?> Function(Uri uri);

/// A networking-only lookup for a question the local answer layer could not
/// match.
///
/// The rules are the app's existing privacy rules, applied to chat:
///
/// * [ScopeGate] decides eligibility. A question about anything other than
///   networking is never looked up, so this can never become a general web
///   assistant.
/// * Only a short, redacted query leaves the device. [PrivacySearchService]
///   removes credentials, hostnames and host bits, and the chat shows the
///   exact query for approval before this class is called.
/// * Two no-key sources are tried: DuckDuckGo's instant-answer API, then
///   Wikipedia's search + summary. A result is returned with its source URL;
///   nothing is invented locally.
/// * The caller stores the result as unverified knowledge with its source, so
///   the same question answers offline next time and can be corrected in
///   Memory.
class NetworkingLookupService {
  const NetworkingLookupService._();

  /// The chip the chat offers on an unanswered networking question. Exact
  /// text is what the chat intercepts.
  static const String chip = 'Look this up';

  static const Duration _timeout = Duration(seconds: 12);

  static bool canLookUp(String question) {
    final q = question.trim();
    if (q.length < 8) return false;
    return ScopeGate.isNetworking(q);
  }

  /// The query that would leave the device. Redaction runs first, then the
  /// question is collapsed to one line and capped, so a pasted config cannot
  /// travel as a config.
  static String queryFor(String question) {
    final redacted = PrivacySearchService.redact(question)
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'[?.!]+$'), '')
        .trim();
    return redacted.length <= 160 ? redacted : redacted.substring(0, 160);
  }

  /// Exactly what the approval dialog shows.
  static String preview(String question) =>
      PrivacySearchService.previewPayload(queryFor(question));

  /// Look one question up. [fetch] is injectable so tests never reach the
  /// network. Returns null when the question is out of scope or both sources
  /// have nothing usable.
  static Future<LookupResult?> lookup({
    required String question,
    LookupFetcher? fetch,
  }) async {
    if (!canLookUp(question)) return null;
    final query = queryFor(question);
    if (query.isEmpty) return null;
    final get = fetch ?? _httpBody;
    final instant = await _fromDuckDuckGo(query, get);
    if (instant != null) return instant;
    return _fromWikipedia(query, get);
  }

  static Future<String?> _httpBody(Uri uri) async {
    try {
      final response = await http
          .get(
            uri,
            headers: const {
              // Wikipedia asks clients to identify themselves; the app name
              // and version are already public in About.
              'User-Agent': 'NetBuilder-AI/1.2 (local networking assistant)',
              'Accept': 'application/json',
            },
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return null;
      return response.body;
    } catch (_) {
      // Offline, blocked or a bad gateway: the caller keeps its own answer.
      return null;
    }
  }

  static Future<LookupResult?> _fromDuckDuckGo(
    String query,
    LookupFetcher get,
  ) async {
    final uri = Uri.https('api.duckduckgo.com', '/', {
      'q': query,
      'format': 'json',
      'no_html': '1',
      'skip_disambig': '1',
    });
    final body = await get(uri);
    if (body == null || body.trim().isEmpty) return null;
    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      json = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
    final abstract = (json['AbstractText'] as String? ?? '').trim();
    final heading = (json['Heading'] as String? ?? '').trim();
    final url = (json['AbstractURL'] as String? ?? '').trim();
    if (abstract.length >= 60) {
      return LookupResult(
        title: heading.isEmpty ? query : heading,
        text: abstract,
        sourceLabel: 'DuckDuckGo',
        sourceUrl: url,
        query: query,
      );
    }
    // Related topics are shorter excerpts; a few of them are still more
    // useful than nothing, and every line keeps its own source.
    final related = <String>[];
    final topics = json['RelatedTopics'];
    if (topics is List) {
      for (final topic in topics) {
        if (topic is Map && topic['Text'] is String) {
          final text = (topic['Text'] as String).trim();
          if (text.length >= 40) related.add(text);
          if (related.length >= 3) break;
        }
      }
    }
    if (related.isEmpty) return null;
    return LookupResult(
      title: heading.isEmpty ? query : heading,
      text: related.join('\n\n'),
      sourceLabel: 'DuckDuckGo',
      sourceUrl: url,
      query: query,
    );
  }

  static Future<LookupResult?> _fromWikipedia(
    String query,
    LookupFetcher get,
  ) async {
    String? title;
    try {
      final searchUri = Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': query,
        'srlimit': '1',
        'format': 'json',
        'utf8': '1',
      });
      final body = await get(searchUri);
      if (body == null) return null;
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final results = (decoded['query'] as Map?)?['search'];
        if (results is List && results.isNotEmpty) {
          final first = results.first;
          if (first is Map) title = (first['title'] as String? ?? '').trim();
        }
      }
    } catch (_) {
      return null;
    }
    if (title == null || title.isEmpty) return null;
    try {
      final page = title.replaceAll(' ', '_');
      final summaryUri = Uri.https(
        'en.wikipedia.org',
        '/api/rest_v1/page/summary/${Uri.encodeComponent(page)}',
      );
      final body = await get(summaryUri);
      if (body == null) return null;
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final extract = (decoded['extract'] as String? ?? '').trim();
      if (extract.length < 60) return null;
      final urls = decoded['content_urls'];
      final desktop = urls is Map ? urls['desktop'] : null;
      final url = desktop is Map ? (desktop['page'] as String? ?? '') : '';
      return LookupResult(
        title: (decoded['title'] as String? ?? title).trim(),
        text: extract,
        sourceLabel: 'Wikipedia',
        sourceUrl: url,
        query: query,
      );
    } catch (_) {
      return null;
    }
  }
}
