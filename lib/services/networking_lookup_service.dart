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
/// * Authoritative no-key sources are tried in smart order based on query shape:
///   DuckDuckGo instant-answer API, Wikipedia summary API, Network Engineering
///   Stack Exchange (for operational/troubleshooting/CLI questions), and IETF
///   RFC Datatracker (for RFC/protocol specification questions). A result is
///   returned with its source URL; nothing is invented locally.
/// * The caller may keep the result with its source for review. It is an
///   unverified reference, not a reusable fact for automatic chat answers.
class NetworkingLookupService {
  const NetworkingLookupService._();

  /// The chip the chat offers on an unanswered networking question. Exact
  /// text is what the chat intercepts.
  static const String chip = 'Look this up';

  /// Select the latest actual user message, not a previous lookup action.
  /// Never skip over a different topic to transmit an older question.
  static String? latestQuestion(Iterable<String> newestFirst) {
    for (final text in newestFirst) {
      final q = text.trim();
      final lower = q.toLowerCase();
      if (q.isEmpty || lower == chip.toLowerCase() || lower == '/lookup') {
        continue;
      }
      return canLookUp(q) && !q.startsWith('/') ? q : null;
    }
    return null;
  }

  static const Duration _timeout = Duration(seconds: 12);

  static final RegExp _rfcNumberRe = RegExp(
    r'\brfc\s*-?\s*(\d{3,5})\b',
    caseSensitive: false,
  );
  static final RegExp _standardsRe = RegExp(
    r'\b(rfc|ietf|ieee\s*802|header format|state machine|wire format|protocol spec)\b',
    caseSensitive: false,
  );
  static final RegExp _opsOrConfigRe = RegExp(
    r'\b(how to|how do|why |fix|troubleshoot|not working|error|mismatch|flapping|dropping|configure|config|command|show |debug|tcpdump|wireshark|mikrotik|juniper|fortigate|cisco|ios|junos|routeros|iptables|nftables|netplan|cni|bgp|ospf|eigrp|vlan|trunk|nat|acl|vpn|ipsec|wireguard)\b',
    caseSensitive: false,
  );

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
  /// network. Returns null when the question is out of scope or all sources
  /// have nothing usable.
  static Future<LookupResult?> lookup({
    required String question,
    LookupFetcher? fetch,
  }) async {
    if (!canLookUp(question)) return null;
    final query = queryFor(question);
    if (query.isEmpty) return null;
    final get = fetch ?? _httpBody;
    final providers = _providersFor(query);
    for (final provider in providers) {
      final result = await provider(query, get);
      if (result != null) return result;
    }
    return null;
  }

  static List<Future<LookupResult?> Function(String, LookupFetcher)>
  _providersFor(String query) {
    if (_rfcNumberRe.hasMatch(query) || _standardsRe.hasMatch(query)) {
      return const [
        _fromIetfDatatracker,
        _fromStackExchangeNetworkEng,
        _fromDuckDuckGo,
        _fromWikipedia,
      ];
    }
    if (_opsOrConfigRe.hasMatch(query)) {
      return const [
        _fromStackExchangeNetworkEng,
        _fromDuckDuckGo,
        _fromWikipedia,
        _fromIetfDatatracker,
      ];
    }
    return const [
      _fromDuckDuckGo,
      _fromWikipedia,
      _fromStackExchangeNetworkEng,
      _fromIetfDatatracker,
    ];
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

  static Future<LookupResult?> _fromStackExchangeNetworkEng(
    String query,
    LookupFetcher get,
  ) async {
    try {
      final searchUri =
          Uri.https('api.stackexchange.com', '/2.3/search/advanced', {
            'order': 'desc',
            'sort': 'relevance',
            'site': 'networkengineering',
            'q': query,
            'pagesize': '3',
          });
      final searchBody = await get(searchUri);
      if (searchBody == null || searchBody.trim().isEmpty) return null;
      final searchJson = jsonDecode(searchBody);
      if (searchJson is! Map) return null;
      final items = searchJson['items'];
      if (items is! List || items.isEmpty) return null;

      Map? chosen;
      for (final item in items) {
        if (item is Map && item['accepted_answer_id'] != null) {
          chosen = item;
          break;
        }
      }
      chosen ??=
          items.firstWhere(
                (item) =>
                    item is Map &&
                    ((item['answer_count'] as num?)?.toInt() ?? 0) > 0,
                orElse: () => null,
              )
              as Map?;
      if (chosen == null) return null;

      final title = _decodeHtmlEntities('${chosen['title'] ?? ''}').trim();
      final questionLink = '${chosen['link'] ?? ''}'.trim();
      final acceptedId = chosen['accepted_answer_id'];
      final questionId = chosen['question_id'];

      final Uri answerUri;
      if (acceptedId != null) {
        answerUri =
            Uri.https('api.stackexchange.com', '/2.3/answers/$acceptedId', {
              'order': 'desc',
              'sort': 'activity',
              'site': 'networkengineering',
              'filter': 'withbody',
            });
      } else if (questionId != null) {
        answerUri = Uri.https(
          'api.stackexchange.com',
          '/2.3/questions/$questionId/answers',
          {
            'order': 'desc',
            'sort': 'votes',
            'site': 'networkengineering',
            'filter': 'withbody',
            'pagesize': '1',
          },
        );
      } else {
        return null;
      }

      final ansBody = await get(answerUri);
      if (ansBody == null || ansBody.trim().isEmpty) return null;
      final ansJson = jsonDecode(ansBody);
      if (ansJson is! Map) return null;
      final ansItems = ansJson['items'];
      if (ansItems is! List || ansItems.isEmpty || ansItems.first is! Map) {
        return null;
      }
      final rawHtml = '${(ansItems.first as Map)['body'] ?? ''}';
      final clean = _stripHtml(rawHtml);
      if (clean.length < 60) return null;

      return LookupResult(
        title: title.isEmpty ? query : title,
        text: _truncateClean(clean, 900),
        sourceLabel: 'Network Engineering SE',
        sourceUrl: questionLink,
        query: query,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<LookupResult?> _fromIetfDatatracker(
    String query,
    LookupFetcher get,
  ) async {
    try {
      final numMatch = _rfcNumberRe.firstMatch(query);
      if (numMatch != null) {
        final rfcName = 'rfc${numMatch.group(1)}';
        final docUri = Uri.https(
          'datatracker.ietf.org',
          '/api/v1/doc/document/$rfcName/',
          const {'format': 'json'},
        );
        final body = await get(docUri);
        if (body != null && body.trim().isNotEmpty) {
          final parsed = jsonDecode(body);
          if (parsed is Map) {
            final res = _rfcResultFromMap(parsed, query);
            if (res != null) return res;
          }
        }
      }

      final keyword = query
          .replaceAll(_rfcNumberRe, ' ')
          .replaceAll(_standardsRe, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final searchTerm = keyword.length >= 3 ? keyword : query;
      final searchUri = Uri.https(
        'datatracker.ietf.org',
        '/api/v1/doc/document/',
        {
          'format': 'json',
          'type': 'rfc',
          'title__icontains': searchTerm,
          'limit': '2',
        },
      );
      final body = await get(searchUri);
      if (body == null || body.trim().isEmpty) return null;
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final objects = decoded['objects'];
      if (objects is! List) return null;
      for (final obj in objects) {
        if (obj is Map) {
          final res = _rfcResultFromMap(obj, query);
          if (res != null) return res;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static LookupResult? _rfcResultFromMap(Map doc, String query) {
    final name = '${doc['name'] ?? ''}'.trim();
    final title = '${doc['title'] ?? ''}'.trim();
    final abstract = '${doc['abstract'] ?? ''}'
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (abstract.length < 40) return null;
    final label = name.isNotEmpty
        ? '${name.toUpperCase()}${title.isEmpty ? '' : ': $title'}'
        : title;
    final url = name.isNotEmpty
        ? 'https://datatracker.ietf.org/doc/$name/'
        : '';
    return LookupResult(
      title: label.isEmpty ? query : label,
      text: _truncateClean(abstract, 900),
      sourceLabel: 'IETF Datatracker',
      sourceUrl: url,
      query: query,
    );
  }

  static String _stripHtml(String html) {
    var out = html
        .replaceAll(RegExp(r'<pre[^>]*>', caseSensitive: false), '\n```\n')
        .replaceAll(RegExp(r'</pre>', caseSensitive: false), '\n```\n')
        .replaceAll(RegExp(r'<code[^>]*>', caseSensitive: false), '`')
        .replaceAll(RegExp(r'</code>', caseSensitive: false), '`')
        .replaceAll(
          RegExp(r'</(p|div|li|h\d|br)\b[^>]*>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '- ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ');
    out = _decodeHtmlEntities(out);
    out = out
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return out;
  }

  static String _decodeHtmlEntities(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&nbsp;', ' ');

  static String _truncateClean(String text, int maxLen) {
    if (text.length <= maxLen) return text;
    final slice = text.substring(0, maxLen);
    final lastPeriod = slice.lastIndexOf('. ');
    if (lastPeriod > maxLen ~/ 2) {
      return slice.substring(0, lastPeriod + 1);
    }
    return '${slice.trimRight()}...';
  }
}
