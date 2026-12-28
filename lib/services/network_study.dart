import 'network_study_exam_evidence.dart';
import 'network_study_specialized_evidence.dart';
import 'network_study_diagnostics_followthrough.dart';
import 'network_study_managed_endpoints.dart';
import 'network_study_simulation_reasoning.dart';
import 'network_study_wan_resilience.dart';
import 'network_study_validation.dart';
import 'network_study_switching.dart';
import 'network_study_storage_networks.dart';
import 'network_study_physical.dart';
import 'network_study_observability.dart';
import 'network_study_multicast.dart';
import 'network_study_ipv6_transition.dart';
import 'network_study_industrial.dart';
import 'network_study_home_broadband.dart';
import 'network_study_datacenter.dart';
import 'network_study_boundary.dart';
import 'network_study_applications.dart';
import 'network_study_virtual.dart';
import 'network_study_transport.dart';
import 'network_study_provider.dart';
import 'network_study_campus.dart';
import 'network_study_design.dart';
import 'network_study_entry.dart';
import 'network_study_fundamentals.dart';
import 'network_study_routing.dart';
import 'network_study_services.dart';
import 'network_study_operations.dart';
import 'network_study_wireless.dart';

/// Conservative offline lookup. Never changes plans, runs commands or searches
/// live devices. The caller decides whether a turn is an explanatory question.
class NetworkStudy {
  static const entries = <NetworkStudyEntry>[
    ...networkStudyFundamentals,
    ...networkStudyDesign,
    ...networkStudyRouting,
    ...networkStudyServices,
    ...networkStudyOperations,
    ...networkStudyWireless,
    ...networkStudyWanResilience,
    ...networkStudySimulationReasoning,
    ...networkStudyManagedEndpoints,
    ...networkStudyDiagnosticsFollowthrough,
    ...networkStudySpecializedEvidence,
    ...networkStudyExamEvidence,
    ...networkStudyValidation,
    ...networkStudySwitching,
    ...networkStudyStorageNetworks,
    ...networkStudyPhysical,
    ...networkStudyObservability,
    ...networkStudyMulticast,
    ...networkStudyIpv6Transition,
    ...networkStudyIndustrial,
    ...networkStudyHomeBroadband,
    ...networkStudyDatacenter,
    ...networkStudyBoundary,
    ...networkStudyApplications,
    ...networkStudyTransport,
    ...networkStudyProvider,
    ...networkStudyCampus,
    ...networkStudyVirtual,
  ];

  static final _diacritics = RegExp(
    r'[\u0640\u064b-\u065f\u0670\u06d6-\u06ed]',
  );
  static final _word = RegExp(r'[a-z0-9]+|[\u0621-\u063a\u0641-\u064a]+');
  static final _question = RegExp(
    r'(^| )(what|why|how|explain|describe|difference|compare|define|ما|ماذا|ماهو|ماهي|كيف|لماذا|ليش|شو|اشرح|فرق|الفرق|عرف)( |$)',
  );
  static final _excluded = RegExp(
    r'(^| )(hack|exploit|payload|bypass|steal|crack|brute force|malware|phish|recipe|poem|اختراق|استغلال ثغره|تجاوز|سرقة|وصفة|قصيدة)( |$)',
  );

  static String _normalized(String value) {
    const source = 'اأإآٱىة٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    const target = 'ااااايه01234567890123456789';
    final cleaned = value.toLowerCase().replaceAll(_diacritics, '');
    final s = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      final pos = source.indexOf(cleaned[i]);
      s.write(pos < 0 ? cleaned[i] : target[pos]);
    }
    return _word.allMatches(s.toString()).map((m) => m[0]!).join(' ');
  }

  static final _catalog = [
    for (final entry in entries)
      (
        entry: entry,
        phrases: {
          for (final alias in [...entry.aliases, entry.title, entry.titleAr])
            _normalized(alias),
        }.where((phrase) => phrase.contains(' ')).toList(growable: false),
      ),
  ];

  // Only inspect aliases beginning with a token pair present in the query.
  // Keeping the exact phrase/ranking rules makes the larger list cheaper
  // without treating near matches as facts.
  static final _byPrefix = _makePrefixIndex();

  static Map<String, List<(String, NetworkStudyEntry, int)>>
  _makePrefixIndex() {
    final index = <String, List<(String, NetworkStudyEntry, int)>>{};
    for (final item in _catalog) {
      for (final phrase in item.phrases) {
        final tokens = phrase.split(' ');
        final prefix = tokens.take(2).join(' ');
        final score = tokens.length * 100 + phrase.length;
        index.putIfAbsent(prefix, () => []).add((phrase, item.entry, score));
      }
    }
    return index;
  }

  // Only an explicit explanation whose entire topic is a unique catalog alias
  // can take precedence over the general conversational heuristics.
  static final _exactPhrases = <String, NetworkStudyEntry?>{
    for (final item in _catalog)
      for (final phrase in item.phrases) phrase: item.entry,
  };
  static final _ambiguousPhrases = <String>{
    for (final item in _catalog)
      for (final phrase in item.phrases)
        if (_exactPhrases[phrase]?.id != item.entry.id) phrase,
  };
  static final _explicitExplain = RegExp(
    r'^(?:please )?(?:explain|describe|define|\u0627\u0634\u0631\u062d|\u0648\u0636\u062d) (.+)$',
  );

  static String? explainExact(String raw, {required bool arabic}) {
    final entry = exactEntry(raw);
    return arabic ? entry?.arabic : entry?.english;
  }

  static NetworkStudyEntry? exactEntry(String raw) {
    if (raw.length > 330 || raw.contains('\n')) return null;
    final query = _normalized(raw);
    if (_excluded.hasMatch(query)) return null;
    final phrase = _explicitExplain.firstMatch(query)?[1];
    if (phrase == null || _ambiguousPhrases.contains(phrase)) return null;
    return _exactPhrases[phrase] ??
        (_ambiguousPhrases.contains(query) ? null : _exactPhrases[query]);
  }

  static NetworkStudyEntry? find(String raw, {String? canonical}) {
    if (raw.length > 400 || (canonical?.length ?? 0) > 600) return null;
    final query = _normalized(raw);
    if (query.length > 330 || _excluded.hasMatch(query)) return null;
    if (!_question.hasMatch(query) &&
        !raw.contains('?') &&
        !raw.contains('؟')) {
      return null;
    }
    final alternate = canonical == null ? '' : _normalized(canonical);
    if (_excluded.hasMatch(alternate)) return null;
    final scores = <NetworkStudyEntry, int>{};
    for (final sentence in {query, alternate}) {
      final tokens = sentence.split(' ');
      final haystack = ' $sentence ';
      final visited = <String>{};
      for (var i = 0; i + 1 < tokens.length; i++) {
        final prefix = '${tokens[i]} ${tokens[i + 1]}';
        if (!visited.add(prefix)) continue;
        for (final (phrase, entry, score)
            in _byPrefix[prefix] ??
                const <(String, NetworkStudyEntry, int)>[]) {
          if (score <= (scores[entry] ?? 0)) continue;
          if (haystack.contains(' $phrase ')) scores[entry] = score;
        }
      }
    }
    NetworkStudyEntry? found;
    int best = 0;
    int second = 0;
    for (final MapEntry(key: entry, value: score) in scores.entries) {
      if (score > best) {
        second = best;
        best = score;
        found = entry;
      } else if (score > second) {
        second = score;
      }
    }
    return best == 0 || (second > 0 && best - second < 40) ? null : found;
  }

  static String? answer(String raw, {String? canonical, required bool arabic}) {
    final entry = find(raw, canonical: canonical);
    if (entry == null) return null;
    return arabic ? entry.arabic : entry.english;
  }
}
