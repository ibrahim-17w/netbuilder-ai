import 'casual_english.dart';
import 'fault_report.dart';
import 'knowledge_index.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'networking_language.dart';
import 'networking_calculators.dart';
import 'networking_catalog.dart';
import 'networking_consultant.dart';
import 'networking_design.dart';
import 'networking_fact_book.dart';
import 'networking_playbooks.dart';
import 'phrase_match.dart';
import 'networking_triage.dart';
import 'text_normalization_pipeline.dart';

/// One answer from [NetworkingIntellect], with enough provenance for the chat
/// to route quick replies and for tests to name what was claimed.
class IntellectAnswer {
  final String text;

  /// Matches the `AssistantReply.intent` vocabulary: `howto` for everything
  /// this layer answers, because it answers questions rather than changing a
  /// plan.
  final String intent;

  /// The catalog id or calculator name that produced the answer.
  final String topic;

  const IntellectAnswer(this.text, {this.intent = 'howto', this.topic = ''});
}

/// The senior-engineer layer: deterministic networking reasoning that runs
/// with no model and no API key.
///
/// Three things make an answer feel like an engineer wrote it, and this class
/// does all three:
///
/// * it computes. Route selection, VLSM, subnet splitting, membership,
///   wildcards, BDP, MSS and summarization are arithmetic, so the numbers come
///   out of [NetworkMath]/[NetworkTools] instead of being described.
/// * it compares. Two named technologies get a dimension-by-dimension answer
///   from [networkCatalog], not two separate blurbs stapled together.
/// * it answers the shape that was asked. "What is", "why", "how do I
///   configure", "when should I use" and "it is broken" pull different fields
///   out of the same entry.
///
/// It stays out of the way on purpose: purchase and design advice belongs to
/// [AdvisorService], build requests belong to the planner, and a
/// `conceptOwned` entry only answers a named aspect so the existing concept
/// explainers keep their pinned answers.
class NetworkingIntellect {
  const NetworkingIntellect._();
  // Hoisted hot-path patterns (perf): constructed once instead of per call.
  static final RegExp _rx1 = RegExp(r'\b(?:export|improve|suggestions?)\b');
  static final RegExp _rx2 = RegExp(r'\bvalidate\b');
  static final RegExp _rx3 = RegExp(
    r'\bhow\s+(?:do|can|would|should)\s+(?:i|we|you)\b',
  );
  static final RegExp _rx4 = RegExp(r'\bduplicates?\b');
  static final RegExp _rx5 = RegExp(r'\b(?:any|find|check|show|list)\b');
  static final RegExp _rx6 = RegExp(r'\b(?:ips?|address(?:es)?)\b');
  static final RegExp _rx7 = RegExp(
    r'^when\s+(?:should|do|would)\s+(?:i|we)\s+'
    r'(?:use|choose|pick|deploy|prefer)',
  );
  static final RegExp _rx8 = RegExp(
    r'^(?:how|what|why|when|which|where|is|are|does|do|can|should|'
    r'would|could|will|shall|might|explain|describe|compare|tell)\b',
  );
  static final RegExp _rx9 = RegExp(
    r'\b(?:wins?|winning|preferred|prefer|chosen|select\w*|'
    r'installed|install|longest|which\s+route|route\s+selected)\b',
  );
  static final RegExp _rx10 = RegExp(r'\bwhich\b');
  static final RegExp _rx11 = RegExp(r'\broute\b');
  static final RegExp _rx12 = RegExp(
    r'\b(?:vlsm|subnets?|allocate|allocation|address\s+plan)\b',
  );
  static final RegExp _rx13 = RegExp(r'\bhosts?\b');
  static final RegExp _rx14 = RegExp(r'\d+');
  static final RegExp _rx15 = RegExp(r'\b(?:split|carve|divide|break)\b');
  static final RegExp _rx16 = RegExp(
    r'\b(?:match|permit|deny|acl|access-list)\b',
  );
  static final RegExp _rx17 = RegExp(
    r'\b(?:in|inside|part\s+of|belongs?|within|member|contains?)\b',
  );
  static final RegExp _rx18 = RegExp(r'\b(?:wildcard|inverse\s+mask)\b');
  static final RegExp _rx19 = RegExp(r'\b(?:prefix|subnet|mask|block)\b');
  static final RegExp _rx20 = RegExp(
    r'\bhow\s+many\s+(?:ip\s+)?(?:addresses?|ips?)\b',
  );
  static final RegExp _rx21 = RegExp(
    r'\b(?:what|which)\b.*\b(?:switch|router|firewall|access\s+point|'
    r'ap|model|vendor|brand)\b',
  );
  static final RegExp _rx22 = RegExp(
    r'(\d+)\s*(hosts?|users?|devices?|clients?|staff|employees|seats?|'
    r'people|pcs?|phones?)\b',
  );
  static final RegExp _rx23 = RegExp(
    r'^(?:users?|staff|employees|seats?|people)$',
  );
  static final RegExp _rx24 = RegExp(
    r'\b(?:build|create|design|plan|set\s+up|configure|add|remove)\b',
  );
  static final RegExp _rx25 = RegExp(r'\s+');
  static final RegExp _rx26 = RegExp(
    r'\b(?:what|explain|describe|tell|meaning|means|is)\b',
  );
  static final RegExp _rx27 = RegExp(
    r'\b(?:how\s+many|mask|wildcard|split|vlsm|summari[sz]e|route)\b',
  );
  static final RegExp _rx28 = RegExp(r'\bhow\s+many\b');
  static final RegExp _rx29 = RegExp(
    r'\b(?:hosts?|usable|addresses|ips?|devices?)\b',
  );
  static final RegExp _rx30 = RegExp(
    r'^(?:(?:and|so|ok|okay)\s+)?'
    r'(?:(?:what\s+(?:about|of|is)|how\s+about|and)\s*)?'
    r'(/?\d{1,2})\s*\??$',
  );
  static final RegExp _rx31 = RegExp(r'\b(?:mask|netmask)\b');
  static final RegExp _rx32 = RegExp(r'\b(?:wildcard|inverse)\b');
  static final RegExp _rx33 = RegExp(r'\b(?:hosts?|usable|users?|addresses)\b');
  static final RegExp _rx34 = RegExp(
    r'\b(?:bdp|bandwidth[-\s]delay|window\s+size|throughput)\b',
  );
  static final RegExp _rx35 = RegExp(r'\bmss\b');
  static final RegExp _rx36 = RegExp(r'\bmtu\s*(?:of|=|is)?\s*(\d{3,5})');
  static final RegExp _rx37 = RegExp(r'\bgre\b');
  static final RegExp _rx38 = RegExp(r'\bvxlan\b');
  static final RegExp _rx39 = RegExp(r'\b(?:ipsec|esp)\b');
  static final RegExp _rx40 = RegExp(r'\bpppoe\b');
  static final RegExp _rx41 = RegExp(r'\bwireguard\b');
  static final RegExp _rx42 = RegExp(r'\b(?:6in4|ipip)\b');
  static final RegExp _rx43 = RegExp(r'\boverhead\b');
  static final RegExp _rx44 = RegExp(
    r'\b(?:private|public|routable|reserved|rfc\s*1918|apipa|link[-\s]?local|'
    r'loopback|multicast|scope)\b',
  );
  static final RegExp _rx45 = RegExp(
    r'\b(?:summari[sz]e|summary\s+route|supernet|aggregate)\b',
  );
  static final RegExp _rx46 = RegExp(r'\b(?:range|cidrs?|prefix(?:es)?)\b');
  static final RegExp _rx47 = RegExp(
    r'\b(?:buy|purchase|price|pricing|budget|recommend\w*|worth\s+it)\b',
  );
  static final RegExp _rx48 = RegExp(
    r'difference\s+between\s+(.+?)\s+and\s+(.+?)(?:[?!,]|$)',
  );
  static final RegExp _rx49 = RegExp(
    r'^(.+?)\s+(?:vs\.?|versus)\s+(.+?)(?:[?!,]|$)',
  );
  static final RegExp _rx50 = RegExp(
    r'compare\s+(.+?)\s+(?:and|to|with)\s+(.+?)(?:[?!,]|$)',
  );
  static final RegExp _rx51 = RegExp(r'^(.+?)\s+or\s+(.+?)(?:[?!,]|$)');
  static final RegExp _rx52 = RegExp(r'[?.!,]+$');
  static final RegExp _rx53 = RegExp(
    r'\b(?:troubleshoot\w*|not\s+working|fails?|failing|failure|broken|'
    r'debug|diagnose|issue|problem|stuck|down|cannot|can\x27t|keeps?)\b',
  );
  static final RegExp _rx54 = RegExp(
    r'\b(?:why\s+(?:is|does|do|are|would|should)|why)\b',
  );
  static final RegExp _rx55 = RegExp(
    r'\bhow\s+(?:do|to|can|should|would)\b|\bconfigure\b|\bcommands?\b|'
    r'\bsyntax\b|\bset\s*up\b|\bimplement\b',
  );
  static final RegExp _rx56 = RegExp(
    r'\bwhen\s+(?:should|to|do|would)\b|\bdesign\b|\barchitecture\b|'
    r'\bbest\s+practice\b|\bwhere\s+should\b|\bpros\s+and\s+cons\b|'
    r'\btrade-?offs?\b',
  );
  static final RegExp _rx57 = RegExp(
    r'(\d+(?:\.\d+)?)\s*(g(?:bit|bps|b/s)|m(?:bit|bps|b/s)|k(?:bit|bps|b/s))',
  );
  static final RegExp _rx58 = RegExp(
    r'(\d+(?:\.\d+)?)\s*(?:ms|milliseconds?|msec)\b',
  );

  // --- entry point ---------------------------------------------------------

  static IntellectAnswer? answer(String rawText) {
    final stage = TextNormalizationPipeline.run(rawText);
    final raw = stage.raw.toLowerCase();
    final t = stage.understood;
    if (t.isEmpty) return null;
    final evidence = stage.evidence;

    // Calculations first: a subnet question is not advice, and the number is
    // the whole answer.
    final calc = _calculation(t);
    if (calc != null) return calc;

    // APP ACTIONS BELONG TO ChatCapabilities. "any duplicate ips?" is a check
    // on the open plan, not a lesson about intrusion prevention - and the
    // plural "ips" would otherwise match the IPS entry.
    if (_rx1.hasMatch(t)) {
      return null;
    }
    // "Validate the plan" is the app action. "How do I validate a VLAN design
    // before rollout" is a design-review question, and the verb is the subject.
    if (_rx2.hasMatch(t) && !_rx3.hasMatch(t)) {
      return null;
    }
    if (_rx4.hasMatch(t) && _rx5.hasMatch(t) && _rx6.hasMatch(t)) {
      return null;
    }

    // A pasted syslog line and a connected-but-no-internet report are named
    // states with a fixed order of checks. Both are decoded before the topic
    // corpus, so "%OSPF-5-ADJCHG" is not answered as an OSPF definition and
    // "connected but no internet" is not answered as a Wi-Fi join failure.
    final scenario = NetworkingTriage.scenario(evidence);
    if (scenario != null) {
      return IntellectAnswer(scenario.text, topic: scenario.topic);
    }
    final syslog = NetworkingTriage.syslog(evidence);
    if (syslog != null) {
      return IntellectAnswer(syslog.text, topic: syslog.topic);
    }

    // A head-to-head between two named technologies is a comparison, not a
    // fault to diagnose: "netflow vs sflow" must not be answered with the
    // NetFlow-missing playbook just because both words appear in it. It runs
    // before the fault corpus for exactly that reason, and its own gates keep
    // purchase questions out.
    final comparison = _comparison(t);
    if (comparison != null) return comparison;

    // A named fault state has a specific, testable answer, and it must come
    // before topic matching: "bgp neighbour stuck in active" is not a
    // definition question, and answering it with a BGP overview is exactly
    // the generic answer this layer exists to replace.
    //
    // Two independent symptoms are answered as one hypothesis first: a report
    // that names two different failures usually has one shared dependency, and
    // treating them as two tickets is how a fault gets half-fixed twice.
    final askConfigHowTo = _isConfigHowToWithoutFault(raw);
    final playbookMatches = askConfigHowTo
        ? const <PlaybookMatch>[]
        : NetworkingPlaybooks.matches(evidence, limit: 5);
    final compound = askConfigHowTo
        ? null
        : NetworkingTriage.compound(evidence, playbookMatches);
    if (compound != null) {
      return IntellectAnswer(compound.text, topic: compound.topic);
    }
    if (playbookMatches.isNotEmpty) {
      final playbook = playbookMatches.first.playbook;
      final rendered = NetworkingPlaybooks.render(playbook);
      // The playbook is the ladder; the triage notes are what the user's own
      // wording already proves - one host, everyone, wireless only, since the
      // change. They are appended, never allowed to replace the ladder.
      var notes = NetworkingTriage.annotate(evidence, playbook);
      // "...and now nothing works": a fault that appears right after a
      // change is that change until something proves otherwise, so a named
      // change is said first and the ladder for the symptom follows it.
      final change = NetworkingTriage.change(evidence);
      final lead = FaultReport.afterChange(evidence) && change != null
          ? '${change.text}\n\n'
          : '';
      if (lead.isNotEmpty && notes.toLowerCase().contains('change')) {
        notes = '';
      }
      return IntellectAnswer(
        notes.isEmpty ? '$lead$rendered' : '$lead$rendered\n\n$notes',
        topic: change?.topic ?? playbook.id,
      );
    }

    // "Where do I start?" is a method question, and it is answered only after
    // a named fault has had its chance at a specific ladder.
    final method = NetworkingTriage.method(evidence);
    if (method != null) {
      return IntellectAnswer(method.text, topic: method.topic);
    }

    // No playbook fits but a change or a boundary was named: those are still
    // stronger than a definition. "Since we changed the MTU, HTTPS hangs" is
    // a change-correlation question even though no single fault state is
    // named, and "only my laptop cannot reach the file server" is answered by
    // what that scope rules out.
    final change = NetworkingTriage.change(evidence);
    if (change != null) {
      return IntellectAnswer(change.text, topic: change.topic);
    }
    final scope = NetworkingTriage.scopeAnswer(evidence);
    if (scope != null) {
      return IntellectAnswer(scope.text, topic: scope.topic);
    }

    // Capacity and architecture questions have arithmetic as their answer:
    // how many calls fit, what the uplink must be, how large the pool is, how
    // many routes a box holds, where L2 stops, how the address plan is carved,
    // which WAN pattern fits the stated sites, and how to migrate without an
    // outage. This layer runs before topic matching so a generic definition
    // cannot replace the number.
    // The design layer owns the number that follows from a stated scale
    // (headcount, area, block, number of ISPs), and it answers before the
    // selection gate because "what QoS markings should I trust" is a policy
    // question, not a product choice. Its own purchase gate keeps buying out.
    final design = NetworkingDesign.answer(evidence);
    if (design != null) {
      return IntellectAnswer(design.text, topic: design.topic);
    }

    // A plain question about a device itself - "what are routers", "hub vs
    // switch" - is answered from the foundation entries before any gate
    // built for technology questions can refuse it. It names its entry by
    // the shape of the question (see DevicePrimer), so it only fires when
    // the devices are all the question is about.
    final primer = DevicePrimer.resolve(t);
    if (primer != null) {
      return IntellectAnswer(_render(t, primer), topic: primer.id);
    }

    // A selection question ("what VPN should I use for two offices") must not
    // be turned into an architecture lecture by the consultant: the advisor
    // owns the choice between products and standards, and it needs the
    // standing plan to answer it.
    if (_selectionAsk.hasMatch(t) &&
        !_judgementAsk.hasMatch(t) &&
        !_technicalBudget.hasMatch(t)) {
      return null;
    }

    final consulting = NetworkingConsultant.answer(evidence);
    if (consulting != null) {
      return IntellectAnswer(consulting.text, topic: consulting.topic);
    }

    final topic = _bestTopic(t);
    // "When should I use VXLAN" is a design question about a technology, not
    // a purchase: it survives the advice gate. So does a head-to-head between
    // two catalog technologies ("should I use OSPF or EIGRP") - that is a
    // technical comparison, and the advisor answers it with one line.
    // Everything else that asks what to buy, whether it is worth it, or how
    // many to order goes to the advisor.
    final designAsk = _rx7.hasMatch(t);
    // A "should I ..." about operating the network - run, enable, monitor,
    // harden - is a judgement call about infrastructure, not a purchase. The
    // advisor owns device and standard selection; the engineer owns whether
    // to run an IGP over the WAN, so a technology verb lets the topic answer.
    final judgementAsk =
        _judgementAsk.hasMatch(t) && !_acquisitionAsk.hasMatch(t);
    final adviceAsk = _adviceAsk.hasMatch(t) || _shouldLead.hasMatch(t);
    if (adviceAsk &&
        !_technicalBudget.hasMatch(t) &&
        !(designAsk && topic != null) &&
        !judgementAsk) {
      return null;
    }

    final questionShaped = _questionShaped(t);
    if (!questionShaped && _buildAsk.hasMatch(t)) return null;
    if (!questionShaped && !_teachAsk.hasMatch(t)) {
      // A complaint with no symptom ("the network is acting weird") used to
      // fall through as unknown. Three scope/layer/time questions are a more
      // honest answer than silence, and they cost nothing to run.
      final vague = NetworkingTriage.vague(evidence);
      if (vague != null) {
        return IntellectAnswer(vague.text, topic: vague.topic);
      }
      return null;
    }

    // Exact numbers, timers and port lists: a reference question deserves the
    // number, not a paragraph that contains it.
    final fact = NetworkingFactBook.answer(evidence);
    if (fact != null) return IntellectAnswer(fact, topic: 'fact');

    // A device count is a build brief. The planner owns it - but only after a
    // reference fact has had its chance, so "a loop between two switches" is
    // still a fact question and "2 routers and 4 switches" is still a brief.
    if (_deviceCount.hasMatch(t)) return null;

    // The same fact book, for a reference ask with no teaching word in it:
    // "ospf timers", "stp port roles", "bgp weight". These name an entry and
    // one more thing, and the number or the short list is the whole answer -
    // where the entry's full lesson would be the same text the user has
    // just read. A how-to keeps its commands and a fault keeps its ladder.
    final reference = _referenceAsk(t);
    if (reference != null) return IntellectAnswer(reference, topic: 'fact');

    if (topic == null) return null;
    // Some topics already have a concept answer that is pinned by tests and
    // shown by the concept layer. Those only answer a named aspect here -
    // except for an explicit design ask. "When should I use BGP" is not the
    // definition the concept layer pins; it is the when-and-what-it-costs
    // question, and that shape is exactly what the design render exists for.
    if (topic.conceptOwned && !_mentionsAspect(t, topic) && !designAsk) {
      return null;
    }
    return IntellectAnswer(_render(t, topic), topic: topic.id);
  }

  /// The definition of a technology the question names and nothing else.
  ///
  /// [answer] steps aside for an entry marked `conceptOwned`: the concept
  /// layer owns the plain "what is X" question and this layer only answers a
  /// named aspect. That split has a hole - the concept layer has no answer
  /// for several of those entries (OSPF, Wi-Fi, FHRP), so "what is OSPF" had
  /// no route at all to the OSPF entry's own summary. This is that route. It
  /// answers only where [answer] already refused, and with the same gates
  /// that keep build briefs and purchases out.
  static IntellectAnswer? definition(String rawText) {
    final raw = rawText.trim().toLowerCase();
    final canon = CasualEnglish.canonical(raw);
    final t = KnowledgeIndex.correctTypos(NetworkingLanguage.understand(canon));
    if (t.isEmpty) return null;
    final topic = _bestTopic(t);
    if (topic == null || !topic.conceptOwned) return null;
    // Where the concept layer does have its own explainer, it keeps the
    // question: its answer is the one tests pin and users have seen.
    if (_explainedByConceptLayer.contains(topic.id)) return null;
    if (_mentionsAspect(t, topic)) return null;
    if (_deviceCount.hasMatch(t)) return null;
    // Only a question that asks to be taught. A complaint ("ospf is broken")
    // is a diagnosis, and "ospf" typed as a change to a plan is not a
    // definition.
    if (!_teachAsk.hasMatch(t) && !_questionShaped(t)) return null;
    // "Why can't PC1 ping the internet" is a fault with a device in it, not
    // the ICMP lesson.
    if (_howOrFaultShape.hasMatch(t)) return null;
    if (_adviceAsk.hasMatch(t) && !_judgementAsk.hasMatch(t)) return null;
    if (_buildAsk.hasMatch(t) && !_questionShaped(t)) return null;
    return IntellectAnswer(_render(t, topic), topic: topic.id);
  }

  /// One catalog entry rendered for [question], for a caller that has
  /// already chosen the entry (the retrieval index names one; the concept
  /// layer hands one over).
  static String renderTopic(String question, NetworkTech tech) =>
      _render(question, tech);

  /// The concept-owned topics the concept layer answers by itself (through
  /// `_concept` / `_conceptAnswer` in `OfflineAssistantService`). Keep the two
  /// in step: a topic here must never fall through to [definition], and a
  /// concept-owned topic missing here is exactly what [definition] is for.
  static const Set<String> _explainedByConceptLayer = {
    'bgp',
    'eigrp',
    'qos',
    'stp',
    'tcp',
    'mtu',
    'nat',
    'dhcp',
    'dns',
  };

  // --- gates ---------------------------------------------------------------

  static final RegExp _cidr = RegExp(
    r'\b\d{1,3}(?:\.\d{1,3}){3}\s*/\s*\d{1,2}\b',
  );
  static final RegExp _ip = RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}\b');
  // Allows "/24s" - the plural in "split it into /24s" is not a word
  // boundary, so a trailing \b would silently find no target prefix.
  static final RegExp _prefixOnly = RegExp(r'/\s*(\d{1,2})(?!\d)');

  static final RegExp _deviceCount = RegExp(
    r'\b\d{1,3}\s*(?:routers?|switches|switch|pcs?|servers?|laptops?|'
    r'printers?|phones?|firewalls?|tablets?|access\s+points?|aps?)\b',
  );

  static final RegExp _buildAsk = RegExp(
    r'\b(?:build|set\s+up|setup|create|design|plan|make\s+me|draw|deploy)\b',
  );

  /// Purchase and advice language. The advisor answers these with a
  /// recommendation grounded in the plan, which is a better answer than a
  /// definition.
  static final RegExp _adviceAsk = RegExp(
    r'\b(?:should\s+(?:i|we)|do\s+(?:i|we)\s+need|worth\s+it|'
    r'which\s+(?:is|one\s+is)\s+better|better\s+(?:choice|option|buy)|'
    r'recommend\w*|buy|purchase|price|pricing|budget)\b',
  );

  /// A leading "should" with any subject ("should patients get guest wifi")
  /// is the advisor's question just as much as "should I". "what percent
  /// should QoS give the queue" is not - it is a design number.
  static final RegExp _shouldLead = RegExp(r'^should\s+(?!i\b|we\b)');

  /// "what/which ... should I use/get" is a selection question: the advisor
  /// answers it, not the consultant.
  static final RegExp _selectionAsk = RegExp(
    r'\b(?:what|which)\b[^?]*\bshould\s+(?:i|we)\b',
  );

  /// Verbs that make a "should I" question about running the network rather
  /// than buying for it. Deliberately excludes "use" and "get": "should I use
  /// a 2960 or a 3560" and "which should I get" are advisor questions.
  static final RegExp _judgementAsk = RegExp(
    r'\b(?:run|enable|disable|block|allow|keep|monitor|harden|segment|'
    r'isolate|redistribute|troubleshoot|test|verify|configure|originate|'
    r'flood|advertise|summari[sz]e|check|prepare|audit|document)\b',
  );

  /// Words that make it a purchase or a device-selection decision even when a
  /// judgement verb is present.
  static final RegExp _acquisitionAsk = RegExp(
    r'\b(?:buy|purchase|price|pricing|budget|recommend\w*|worth\s+it|'
    r'get\s+for|which\s+(?:router|switch|firewall|ap|access\s+point|'
    r'model|standard|vendor)\b)',
  );

  /// A technical budget (latency, power, queue) is a specification, not a
  /// purchase: the reference fact owns it even though the word "budget"
  /// otherwise routes to the advisor.
  static final RegExp _technicalBudget = RegExp(
    r'\b(?:latency|delay|jitter|power|poe|queue|bandwidth|time|memory|'
    r'address)\s+budget\b',
  );

  /// Words that mean the message is asking to be taught something, even when
  /// it is not shaped like a question ("tell me about vxlan").
  static final RegExp _teachAsk = RegExp(
    r'\b(?:what|why|how|explain|describe|tell\s+me|difference|compare|'
    r'versus|vs|when\s+to|syntax|commands?|configure|configuration|'
    r'troubleshoot|debug|diagnose|work|works|rfc\s*1918|private\s+ipv4)\b',
  );

  static bool _questionShaped(String t) => t.contains('?') || _rx8.hasMatch(t);

  // --- calculators ---------------------------------------------------------

  static IntellectAnswer? _calculation(String t) {
    return _routeChoice(t) ??
        _vlsm(t) ??
        _split(t) ??
        _aclMatch(t) ??
        _membership(t) ??
        _wildcard(t) ??
        _prefixForHosts(t) ??
        _hostsInPrefix(t) ??
        _prefixFollowUp(t) ??
        _maskForPrefix(t) ??
        _subnetFacts(t) ??
        _bandwidthDelay(t) ??
        _mss(t) ??
        _scope(t) ??
        _summarize(t) ??
        _rangeToCidrs(t) ??
        _seniorCalculation(t);
  }

  /// Arithmetic that belongs to its own module: subnet counts, block
  /// boundaries, IGP metrics, spanning-tree cost, tunnel MTU, PoE budget and
  /// transfer time. It runs after the calculators above so the answers that
  /// already exist keep their exact shape, and before every matcher because a
  /// computed number beats a remembered one.
  static IntellectAnswer? _seniorCalculation(String t) {
    final calc = NetworkingCalculators.answer(t);
    if (calc == null) return null;
    return IntellectAnswer(calc.text, topic: calc.topic);
  }

  /// Which of two routes the router installs. The answer is longest-prefix
  /// first, administrative distance only for the same prefix.
  static IntellectAnswer? _routeChoice(String t) {
    final cidrs = _cidrs(t);
    if (cidrs.length < 2) return null;
    final info0 = NetworkTools.subnet(cidrs[0]);
    final info1 = NetworkTools.subnet(cidrs[1]);
    if (info0 == null || info1 == null) return null;

    final routed = _rx9.hasMatch(t) || (_rx10.hasMatch(t) && _rx11.hasMatch(t));
    if (!routed) return null;

    if (info0.prefix != info1.prefix) {
      final info0IsNarrower = info0.prefix > info1.prefix;
      final narrower = info0IsNarrower ? info0 : info1;
      final wider = info0IsNarrower ? info1 : info0;
      final narrowerCidr = '${narrower.network}/${narrower.prefix}';
      final widerCidr = '${wider.network}/${wider.prefix}';

      if (NetworkTools.contains(widerCidr, narrower.network)) {
        return IntellectAnswer(
          '$narrowerCidr wins, for every destination inside it.\n\n'
          '- Longest prefix match runs before administrative distance and '
          'before the metric: a /${narrower.prefix} always beats a '
          '/${wider.prefix} for an address that matches both, whichever '
          'protocol or distance produced each one.\n'
          '- $widerCidr is still used for destinations outside '
          '$narrowerCidr - a summary and a more specific route are supposed '
          'to coexist.\n'
          '- If the more specific route disappears, the router falls back to '
          '$widerCidr, which is exactly why the summary is there.\n\n'
          'For a destination address, the test is: mask the address with each '
          'mask and keep the longest match, then break a tie with distance, '
          'then with the protocol metric.',
          topic: 'route-choice',
        );
      }
      return IntellectAnswer(
        'These two are not competing: neither prefix contains the other, so '
        'each is used only for its own destinations.\n\n'
        '- $narrowerCidr is used inside $narrowerCidr.\n'
        '- $widerCidr is used inside $widerCidr.\n'
        '- The router only compares routes for the *same* destination '
        'prefix; for different prefixes the longest match wins by definition.\n\n'
        'If you expected one to override the other, check whether the two '
        'prefixes really overlap - if they do, the longer mask wins.',
        topic: 'route-choice',
      );
    }

    final prefix = info0.prefix;
    final cidr = '${info0.network}/$prefix';
    // Both routes are the same prefix, so the two protocol names in the
    // question (".../24 ospf or .../24 static") decide which distance each
    // one carries.
    final protocols = _protocolsInOrder(t);
    final p0 = protocols.isNotEmpty ? protocols[0] : null;
    final p1 = protocols.length > 1 ? protocols[1] : null;

    if (p0 != null && p1 != null && p0.$1 != p1.$1) {
      final lower = p0.$2 <= p1.$2 ? p0 : p1;
      final higher = p0.$2 <= p1.$2 ? p1 : p0;
      return IntellectAnswer(
        '$cidr from ${lower.$1} wins.\n\n'
        '- Both routes are for the same prefix length, so longest prefix '
        'match cannot separate them - administrative distance does.\n'
        '- ${lower.$1} has distance ${lower.$2}; ${higher.$1} has distance '
        '${higher.$2}. The lower number is installed.\n'
        '- If the distances tied, the protocol metric would decide, and equal '
        'metrics would install both for ECMP.\n\n'
        'Reference: connected 0, static 1, eBGP 20, EIGRP 90, OSPF 110, '
        'IS-IS 115, RIP 120, iBGP 200.',
        topic: 'route-choice',
      );
    }

    return IntellectAnswer(
      'For $cidr the distance list decides, because both routes have the same '
      'prefix length.\n\n'
      '- Connected 0, static 1, eBGP 20, EIGRP 90, OSPF 110, IS-IS 115, '
      'RIP 120, iBGP 200: the lowest distance is installed.\n'
      '- A tie on distance falls through to the protocol metric, and equal '
      'metrics install both routes for ECMP.\n'
      '- If one advertiser used a longer prefix it would win outright, before '
      'any of this.\n\n'
      'Check the result with `show ip route $cidr`, which prints the source '
      'and distance it actually chose.',
      topic: 'route-choice',
    );
  }

  static List<(String, int)> _protocolsInOrder(String t) {
    final found = <(int, String, int)>[];
    for (final entry in _distance.entries) {
      final m = RegExp(
        '(?:^|[^a-z0-9])${RegExp.escape(entry.key)}(?:[^a-z0-9]|\$)',
      ).firstMatch(t);
      if (m == null) continue;
      found.add((m.start, entry.key, entry.value));
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final entry in found) (entry.$2, entry.$3)];
  }

  static const Map<String, int> _distance = {
    'connected': 0,
    'static': 1,
    'ebgp': 20,
    'bgp': 20,
    'eigrp': 90,
    'ospf': 110,
    'isis': 115,
    'rip': 120,
    'ibgp': 200,
  };

  /// Variable-length subnet design: largest requirement first, smallest block
  /// that fits, then the leftovers stated as leftovers.
  static IntellectAnswer? _vlsm(String t) {
    final cidr = _firstCidr(t);
    if (cidr == null) return null;
    if (!_rx12.hasMatch(t)) {
      return null;
    }
    final numbers = _hostNumbers(t, cidr);
    if (numbers.length < 2) return null;

    final plan = NetworkMath.vlsm(cidr, [
      for (var i = 0; i < numbers.length; i++)
        (name: 'Subnet ${i + 1}', hosts: numbers[i]),
    ]);
    if (plan.isEmpty) return null;

    final b = StringBuffer();
    b.writeln(
      'VLSM plan for $cidr - allocate largest first so no block is wasted:',
    );
    for (final row in plan) {
      if (row.network.isEmpty) {
        b.writeln('- ${row.hostsRequested} hosts: ${row.note}');
        continue;
      }
      b.writeln(
        '- ${row.hostsRequested} hosts -> ${row.network}  '
        '(${row.usableHosts} usable, mask ${row.mask}, '
        '${row.firstHost}-${row.lastHost}, broadcast ${row.broadcast})',
      );
    }

    final parsed = NetworkTools.parseCidr(cidr);
    if (parsed != null) {
      final total = 1 << (32 - parsed.$2);
      var used = 0;
      for (final row in plan) {
        if (row.network.isNotEmpty) used += 1 << (32 - row.prefix);
      }
      if (used < total) {
        b.writeln(
          '\n$total addresses in $cidr: $used allocated, '
          '${total - used} free for growth.',
        );
      }
    }
    b.writeln(
      'Give each block its gateway on the first usable address and keep one '
      'scheme across sites; a plan that changes convention per site is the '
      'one that gets a duplicate gateway.',
    );
    return IntellectAnswer(b.toString().trim(), topic: 'vlsm');
  }

  /// The host counts in "5 subnets with 100, 50, 20, 10 and 2 hosts from
  /// 192.168.1.0/24" - the numbers between the base block and the word hosts.
  static List<int> _hostNumbers(String t, String cidr) {
    final m = _rx13.firstMatch(t);
    if (m == null) return const [];
    var head = t.substring(0, m.start).replaceAll(cidr, ' ');
    head = head.replaceAll(_prefixOnly, ' ');
    final withIndex = head.lastIndexOf(' with ');
    if (withIndex != -1) head = head.substring(withIndex + 6);
    final numbers = <int>[];
    for (final match in _rx14.allMatches(head)) {
      final value = int.tryParse(match.group(0)!);
      if (value != null && value > 0 && value <= 1000000) numbers.add(value);
    }
    return numbers;
  }

  /// Equal-sized split: "split 10.0.0.0/22 into /24s".
  static IntellectAnswer? _split(String t) {
    if (!_rx15.hasMatch(t)) return null;
    final cidr = _firstCidr(t);
    if (cidr == null) return null;
    final parsed = NetworkTools.parseCidr(cidr);
    if (parsed == null) return null;
    final basePrefix = parsed.$2;

    int? target;
    for (final match in _prefixOnly.allMatches(t)) {
      final value = int.tryParse(match.group(1) ?? '');
      if (value == null || value <= basePrefix || value > 32) continue;
      target = value;
      break;
    }
    if (target == null) return null;

    final count = NetworkMath.splitCount(cidr, target);
    if (count == 0) return null;
    if (count > 4096) {
      return IntellectAnswer(
        'That is $count /$target subnets, which is past the point where a list '
        'is useful. Summarize instead: write the covering route, or split one '
        'level at a time (`$cidr` into /${basePrefix + 4}, then each block '
        'again).',
        topic: 'split',
      );
    }

    final list = NetworkMath.split(cidr, target);
    final b = StringBuffer();
    b.writeln('$cidr splits into $count /$target subnets:');
    final shown = list.length > 16 ? list.take(12).toList() : list;
    for (final block in shown) {
      b.writeln('- $block');
    }
    if (shown.length < list.length) {
      b.writeln('- ... and ${list.length - shown.length} more');
    }
    b.writeln(
      '\nEach block has ${(1 << (32 - target)) - 2} usable hosts; the '
      'first is the network and the last is the broadcast.',
    );
    return IntellectAnswer(b.toString().trim(), topic: 'split');
  }

  /// "Does 10.1.2.3 match permit 10.1.0.0 0.0.255.255" - the ACL test is a
  /// bitwise AND against the inverted wildcard, not a string compare.
  static IntellectAnswer? _aclMatch(String t) {
    if (!_rx16.hasMatch(t)) {
      return null;
    }
    final ips = _ips(t);
    // host + network + wildcard. Two addresses with no wildcard is a
    // different question (membership), and the wildcard is what makes this
    // one an ACL test.
    if (ips.length != 3) return null;
    final address = ips[0];
    final network = ips[1];
    final wildcard = ips[2];
    if (!wildcard.startsWith('0.')) return null;
    final addressInt = NetworkTools.ipToInt(address);
    final wildcardInt = NetworkTools.ipToInt(wildcard);
    final networkInt = NetworkTools.ipToInt(network);
    if (addressInt == null || wildcardInt == null || networkInt == null) {
      return null;
    }
    final inverted = (~wildcardInt) & 0xFFFFFFFF;
    final matches = (addressInt & inverted) == (networkInt & inverted);
    return IntellectAnswer(
      matches
          ? 'Yes - $address matches `$network $wildcard`.\n\n'
                'The test is `(address AND NOT wildcard) == '
                '(network AND NOT wildcard)`. A wildcard bit of 0 means '
                '"must match" and 1 means "do not care", so with $wildcard '
                'only the first octet is actually compared.'
          : 'No - $address does not match `$network $wildcard`.\n\n'
                'The test is `(address AND NOT wildcard) == '
                '(network AND NOT wildcard)`. With wildcard $wildcard only the '
                'first octet is compared, and this address differs there.',
      topic: 'acl-match',
    );
  }

  /// Is an address inside a prefix.
  static IntellectAnswer? _membership(String t) {
    final cidr = _firstCidr(t);
    if (cidr == null) return null;
    final info = NetworkTools.subnet(cidr);
    if (info == null) return null;
    final base = cidr.split('/').first.trim();
    final candidates = _ips(t).where((ip) => ip != base).toList();
    if (candidates.length != 1) return null;
    if (!_rx17.hasMatch(t)) {
      return null;
    }
    final host = candidates.first;
    final inside = NetworkTools.contains(cidr, host);
    if (inside) {
      return IntellectAnswer(
        'Yes - $host is inside $cidr.\n\n'
        '- Network ${info.network}, mask ${info.mask}, '
        'broadcast ${info.broadcast}\n'
        '- Usable range ${info.firstHost} - ${info.lastHost} '
        '(${info.usableHosts} hosts)\n\n'
        'The test: the first ${info.prefix} bits of $host equal the first '
        '${info.prefix} bits of ${info.network}. A host answers directly when '
        'both sides use the same mask; a wrong mask on either side is the '
        'usual reason two hosts that look local cannot reach each other.',
        topic: 'membership',
      );
    }
    final hostInt = NetworkTools.ipToInt(host);
    final sameWidth = hostInt == null
        ? null
        : '${NetworkTools.intToIp(hostInt & _mask(info.prefix))}/${info.prefix}';
    return IntellectAnswer(
      'No - $host is not in $cidr.\n\n'
      '- $cidr covers ${info.firstHost} - ${info.lastHost}\n'
      '${sameWidth == null ? '' : '- At the same width, $host falls in '
                '$sameWidth\n\n'}'
      'The first ${info.prefix} bits differ. If you expected this to be local, '
      'one side has the wrong mask or the wrong gateway for this block.',
      topic: 'membership',
    );
  }

  /// Wildcard (inverse) mask, and the ACL line that uses it.
  static IntellectAnswer? _wildcard(String t) {
    if (!_rx18.hasMatch(t)) return null;
    final cidr = _firstCidr(t);
    final parsed = cidr == null ? null : NetworkTools.parseCidr(cidr);
    final prefix = parsed?.$2 ?? _firstPrefix(t);
    if (prefix == null) {
      return IntellectAnswer(
        'A wildcard mask is the bitwise inverse of a subnet mask, and it is '
        'written that way because an ACL asks "which bits must match?" rather '
        'than "which bits are the network?".\n\n'
        '- 0 means the bit must match; 1 means "do not care".\n'
        '- /24 mask 255.255.255.0 -> wildcard 0.0.0.255\n'
        '- /26 mask 255.255.255.192 -> wildcard 0.0.0.63\n'
        '- /27 mask 255.255.255.224 -> wildcard 0.0.0.31\n\n'
        'The common mistake is reading the wildcard as "the remaining bits" '
        'in the high octets - it is the complement of the mask, so it always '
        'sits in the low bits of the block.',
        topic: 'wildcard',
      );
    }
    final wildcard = NetworkMath.wildcardFromPrefix(prefix);
    final mask = NetworkTools.prefixToMask(prefix);
    final network = parsed == null
        ? null
        : NetworkTools.intToIp(parsed.$1 & _mask(parsed.$2));
    final b = StringBuffer();
    b.writeln(
      'For /$prefix the wildcard (inverse) mask is $wildcard '
      '(subnet mask $mask).',
    );
    b.writeln();
    b.writeln('- Bitwise NOT of $mask is $wildcard.');
    b.writeln(
      '- 0 means "must match", 1 means "do not care", so $wildcard fixes the '
      'first $prefix bits.',
    );
    if (network != null) {
      b.writeln(
        '- ACL line: `access-list 10 permit $network $wildcard` matches every '
        'address in $network/$prefix.',
      );
    }
    b.writeln(
      '- For a single host, use `host <address>`, which is the same as '
      'wildcard 0.0.0.0.',
    );
    return IntellectAnswer(b.toString().trim(), topic: 'wildcard');
  }

  /// "What prefix do I need for 500 hosts" and "how many IP addresses do I
  /// need for 500 users" - the reverse of the usual host-count question.
  static IntellectAnswer? _prefixForHosts(String t) {
    final asksBlock = _rx19.hasMatch(t);
    // A capacity question is the same arithmetic even when it never says
    // "prefix": "how many IP addresses do I need for 500 users" has to be
    // answered with a block, not with a number range.
    final asksCount = _rx20.hasMatch(t);
    if (!asksBlock && !asksCount) return null;
    // "What switch do I need for a classroom block with 30 pcs" is a device
    // choice, not address maths: "block" there is a building, not a subnet.
    if (_firstCidr(t) == null && _rx21.hasMatch(t)) {
      return null;
    }
    if (_firstCidr(t) != null) return null;
    final m = _rx22.firstMatch(t);
    if (m == null) return null;
    final want = int.tryParse(m.group(1)!);
    if (want == null || want < 1 || want > 16000000) return null;
    final noun = m.group(2)!;
    // One address per person is not how a LAN sizes: a user is a laptop plus
    // a phone plus the printer and the camera next to them. Ask for the
    // block that holds the seats with the usual headroom.
    final people = _rx23.hasMatch(noun);
    final seats = people ? (want * 1.5).ceil() : want;
    final prefix = NetworkMath.prefixForHosts(seats);
    final info = NetworkTools.subnet('0.0.0.0/$prefix');
    if (info == null) return null;
    return IntellectAnswer(
      'For $want $noun, plan a /$prefix.\n\n'
      '- Mask ${info.mask}, ${info.usableHosts} usable addresses '
      '(${info.totalAddresses} total).\n'
      '- /30 is the point-to-point choice: 2 usable, and ${want == 2 ? 'that '
                'is exactly what a link needs' : 'nothing wasted on a link'}.\n'
      '- Ask for growth: a block that is 80% full on day one is a redesign in '
      'a year, so size to the next power of two unless addresses are tight.',
      topic: 'prefix-for-hosts',
    );
  }

  /// "what is ip 192.168.1.1/24" - the actual math for one address/prefix:
  /// network, mask, range, broadcast and usable count.
  static IntellectAnswer? _subnetFacts(String t) {
    final cidrs = _cidrs(t);
    if (cidrs.length != 1) return null;
    // A whole brief that happens to contain a subnet is a plan, not a subnet
    // question: "Build a corporate network ... use 192.168.10.0/24 at HQ"
    // must never be answered as if it were "what is 192.168.10.0/24".
    if (_rx24.hasMatch(t)) {
      return null;
    }
    if (t.split(_rx25).length > 16) return null;
    final cidr = cidrs.single;
    if (!_rx26.hasMatch(t)) {
      return null;
    }
    if (_rx27.hasMatch(t)) {
      return null;
    }
    final info = NetworkTools.subnet(cidr);
    if (info == null) return null;
    final host = cidr.split('/').first;
    return IntellectAnswer(
      '$cidr sits in ${info.network}/${info.prefix}.\n\n'
      '- Mask ${info.mask} (wildcard '
      '${NetworkMath.wildcardFromPrefix(info.prefix)}).\n'
      '- Usable range ${info.firstHost} - ${info.lastHost}, '
      'broadcast ${info.broadcast}.\n'
      '- ${info.usableHosts} usable host addresses '
      '(${info.totalAddresses} total).\n'
      '- $host is one host in that block: the first address is the network, '
      'the last is the broadcast.',
      topic: 'subnet-facts',
    );
  }

  /// "How many hosts does a /28 hold" - the count, the mask and the range.
  static IntellectAnswer? _hostsInPrefix(String t) {
    if (!_rx28.hasMatch(t)) return null;
    if (!_rx29.hasMatch(t)) {
      return null;
    }
    final cidr = _firstCidr(t);
    final prefix = cidr != null
        ? NetworkTools.parseCidr(cidr)?.$2
        : _firstPrefix(t);
    if (prefix == null) return null;
    return _hostsForPrefix(prefix, cidr: cidr);
  }

  /// A bare prefix as a follow-up: "/32", "what about /31?".
  ///
  /// The export caught this losing the thread: after "/28 has 14 usable host
  /// addresses", the user asked "what about /32" and got the generic "tell me
  /// the devices and routing you want" prompt. A prefix on its own is a
  /// complete subnet question, and answering it needs no context beyond the
  /// prefix itself.
  static IntellectAnswer? _prefixFollowUp(String t) {
    final m = _rx30.firstMatch(t.trim());
    if (m == null) return null;
    final prefix = int.tryParse(m.group(1)!.replaceAll('/', ''));
    if (prefix == null || prefix < 0 || prefix > 32) return null;
    return _hostsForPrefix(prefix, label: '/$prefix');
  }

  /// The host-count answer for one prefix, shared by the "how many hosts"
  /// reader and the bare-prefix follow-up so the two can never disagree.
  static IntellectAnswer? _hostsForPrefix(
    int prefix, {
    String? cidr,
    String? label,
  }) {
    final info = NetworkTools.subnet('0.0.0.0/$prefix');
    if (info == null) return null;
    final bits = 32 - prefix;
    final pointToPoint = prefix == 31;
    final usable = pointToPoint ? 2 : info.usableHosts;
    final b = StringBuffer();
    b.writeln(
      '${cidr ?? label ?? '/$prefix'} has $usable usable host addresses.',
    );
    b.writeln();
    b.writeln(
      '- Mask ${info.mask}, ${info.totalAddresses} addresses in total '
      '(${bits == 0 ? 'one address' : '2^$bits'}).',
    );
    if (pointToPoint) {
      b.writeln(
        '- A /31 is the RFC 3021 point-to-point form: both addresses are '
        'usable, with no network or broadcast address, which is why it is '
        'preferred for router-to-router links.',
      );
    } else if (prefix == 32) {
      b.writeln(
        '- A /32 is a single host route: one address, used for a '
        'loopback or a host route, not for a LAN.',
      );
    } else {
      b.writeln(
        '- Network ${info.network}, first host ${info.firstHost}, last '
        'host ${info.lastHost}, broadcast ${info.broadcast}.',
      );
      b.writeln(
        '- The network and broadcast addresses are reserved, which is '
        'why the count is 2^n - 2, not 2^n.',
      );
    }
    b.writeln(
      '- Size to growth: a block at 80% on day one is a redesign in a '
      'year, so take the next power of two unless addresses are tight.',
    );
    return IntellectAnswer(b.toString().trim(), topic: 'hosts-in-prefix');
  }

  /// "What mask is a /29" - the dotted mask, the block size and the range.
  /// A mask is not a number to memorise; it is the first N bits, and knowing
  /// the block size it leaves is what makes a /29 answer useful on the spot.
  static IntellectAnswer? _maskForPrefix(String t) {
    if (!_rx31.hasMatch(t)) return null;
    if (_rx32.hasMatch(t)) return null;
    if (_rx33.hasMatch(t)) {
      return null;
    }
    final cidr = _firstCidr(t);
    final prefix = cidr != null
        ? NetworkTools.parseCidr(cidr)?.$2
        : _firstPrefix(t);
    if (prefix == null) return null;
    final info = NetworkTools.subnet('0.0.0.0/$prefix');
    if (info == null) return null;
    final mask = info.mask;
    final wildcard = NetworkMath.wildcardFromPrefix(prefix);
    final b = StringBuffer();
    b.writeln('/$prefix is mask $mask (wildcard $wildcard).');
    b.writeln();
    b.writeln(
      '- Block size ${info.totalAddresses} addresses, so every network in '
      'this block starts on a multiple of it.',
    );
    if (prefix <= 30) {
      b.writeln(
        '- ${info.usableHosts} usable addresses '
        '(${info.firstHost} - ${info.lastHost}), broadcast '
        '${info.broadcast}.',
      );
    }
    if (prefix == 31) {
      b.writeln(
        '- A /31 has two addresses and no network or broadcast, which is why '
        'RFC 3021 prefers it on router-to-router links.',
      );
    }
    if (prefix == 32) {
      b.writeln(
        '- A /32 is one address: a host route or a loopback, never a LAN.',
      );
    }
    b.writeln(
      '- Masks are contiguous: the prefix bits are 1s, the rest are 0s. A '
      'non-contiguous mask such as 255.255.0.255 is not a prefix, and most '
      'platforms reject it.',
    );
    b.writeln();
    b.writeln(
      'Said the way a config says it: ip address ${info.network} $mask, or '
      'ip address ${info.network}/$prefix.',
    );
    return IntellectAnswer(b.toString().trim(), topic: 'mask-for-prefix');
  }

  /// Bandwidth-delay product: why a fast, long path still transfers slowly.
  static IntellectAnswer? _bandwidthDelay(String t) {
    if (!_rx34.hasMatch(t)) {
      return null;
    }
    final rate = _rateBits(t);
    final rttMs = _millis(t);
    if (rate == null || rttMs == null) return null;
    final rttSeconds = rttMs / 1000;
    final bdpBytes = rate / 8 * rttSeconds;
    final window = 64 * 1024;
    final windowedMbps = window * 8 / rttSeconds / 1000000;
    return IntellectAnswer(
      'At ${_rateLabel(rate)} with a ${_num(rttMs)} ms RTT:\n\n'
      '- Bandwidth-delay product = ${_bytes(bdpBytes)}. That is how much data '
      'must be in flight to fill the path.\n'
      '- A single TCP flow with a 64 KB window tops out near '
      '${windowedMbps.toStringAsFixed(1)} Mbps, however fast the link is.\n'
      '- Fix it with window scaling (RFC 7323) and a receive window at least '
      'the BDP, or with several parallel flows; a bigger link alone does not '
      'raise a single flow\'s ceiling.\n\n'
      'Check it on the host, not the router: `ss -ti` on Linux shows the '
      'congestion window and RTT actually in use.',
      topic: 'bdp',
    );
  }

  /// MTU/MSS through a tunnel.
  static IntellectAnswer? _mss(String t) {
    if (!_rx35.hasMatch(t)) return null;
    final mtuMatch = _rx36.firstMatch(t);
    final overhead = _overhead(t);
    if (mtuMatch == null && overhead == null) return null;

    final mtu = mtuMatch != null
        ? int.tryParse(mtuMatch.group(1)!)
        : 1500 - (overhead ?? 0);
    if (mtu == null || mtu < 576 || mtu > 9216) return null;
    final mss = mtu - 40;
    final b = StringBuffer();
    if (overhead != null && mtuMatch == null) {
      b.writeln(
        'A ${_overheadName(t)} tunnel costs $overhead bytes, so inside it:',
      );
    } else {
      b.writeln('With an MTU of $mtu:');
    }
    b.writeln();
    b.writeln('- MSS = MTU - 40 = $mss (20 bytes IPv4 + 20 bytes TCP).');
    b.writeln('- For IPv6 the headers are 60 bytes, so MSS is ${mtu - 60}.');
    b.writeln(
      '- Configure `ip tcp adjust-mss $mss` and `ip mtu $mtu` on the tunnel '
      'interface rather than trusting PMTUD alone.',
    );
    b.writeln(
      '- The failure it prevents: small pings pass, large transfers or '
      'logins hang, because ICMP fragmentation-needed never arrives.',
    );
    return IntellectAnswer(b.toString().trim(), topic: 'mss');
  }

  static int? _overhead(String t) {
    if (_rx37.hasMatch(t)) return 24;
    if (_rx38.hasMatch(t)) return 50;
    if (_rx39.hasMatch(t)) return 73;
    if (_rx40.hasMatch(t)) return 8;
    if (_rx41.hasMatch(t)) return 60;
    if (_rx42.hasMatch(t)) return 20;
    if (_rx43.hasMatch(t)) return null;
    return null;
  }

  static String _overheadName(String t) {
    if (_rx37.hasMatch(t)) return 'GRE';
    if (_rx38.hasMatch(t)) return 'VXLAN';
    if (_rx39.hasMatch(t)) return 'IPsec';
    if (_rx40.hasMatch(t)) return 'PPPoE';
    if (_rx41.hasMatch(t)) return 'WireGuard';
    return 'tunnel';
  }

  /// Where an address sits: private, public, CGNAT, documentation, and so on.
  static IntellectAnswer? _scope(String t) {
    if (!_rx44.hasMatch(t)) {
      return null;
    }
    if (_firstCidr(t) != null) return null;
    final ips = _ips(t);
    if (ips.isEmpty) return null;
    final ip = ips.first;
    final scope = NetworkMath.scope(ip);
    final routable = scope == IpScope.publicAddress;
    return IntellectAnswer(
      '$ip is ${scope.label}.\n\n'
      '- ${routable ? 'It can be routed on the public internet if a provider announces it.' : 'It is not routable on the public internet; it needs NAT or a tunnel to reach it.'}\n'
      '- Classful class: ${NetworkMath.classfulClass(ip)} '
      '(default mask ${NetworkMath.classfulMask(ip)}).\n'
      '- RFC 1918 space is 10/8, 172.16/12 and 192.168/16; 100.64/10 is carrier '
      'NAT and is often mistaken for private space.\n\n'
      'In a lab, a documentation range (192.0.2.0/24, 198.51.100.0/24, '
      '203.0.113.0/24) keeps example configs from colliding with real '
      'addresses.',
      topic: 'scope',
    );
  }

  /// Route summarization.
  static IntellectAnswer? _summarize(String t) {
    if (!_rx45.hasMatch(t)) {
      return null;
    }
    final cidrs = _cidrs(t);
    if (cidrs.length < 2) return null;
    final result = NetworkMath.summarize(cidrs);
    if (result.isEmpty) return null;
    final b = StringBuffer();
    b.writeln('${cidrs.join(' + ')} summarizes to:');
    for (final cidr in result) {
      b.writeln('- $cidr');
    }
    b.writeln(
      '\nOnly summarize when every address in the shorter prefix is really '
      'reachable that way - a summary that covers blocks you do not own '
      'black-holes them.',
    );
    return IntellectAnswer(b.toString().trim(), topic: 'summarize');
  }

  /// Range to CIDR list, the translation a firewall rule needs.
  static IntellectAnswer? _rangeToCidrs(String t) {
    if (!_rx46.hasMatch(t)) {
      return null;
    }
    final ips = _ips(t);
    if (ips.length < 2) return null;
    final list = NetworkMath.rangeToCidrs(ips[0], ips[1]);
    if (list.isEmpty) return null;
    return IntellectAnswer(
      '${ips[0]} - ${ips[1]} is covered exactly by:\n\n'
      '${[for (final cidr in list) '- $cidr'].join('\n')}\n\n'
      'Shortest possible list: each entry is the largest aligned block that '
      'fits, which is why a range does not always collapse to one prefix.',
      topic: 'range',
    );
  }

  // --- comparison ----------------------------------------------------------

  static IntellectAnswer? _comparison(String t) {
    // A purchase is not a comparison. "Should I buy Cat6 or Cat6a" wants a
    // recommendation grounded in the job, and that is the advisor's answer.
    if (_rx47.hasMatch(t)) {
      return null;
    }
    final pair = _pair(t);
    if (pair == null) return null;
    final a = _topicFor(pair.$1);
    final b = _topicFor(pair.$2);
    if (a == null || b == null || a.id == b.id) return null;

    final out = StringBuffer();
    out.writeln('${a.name} vs ${b.name}');
    out.writeln();
    out.writeln('What each one is');
    out.writeln('- ${a.name}: ${a.summary}');
    out.writeln('- ${b.name}: ${b.summary}');
    out.writeln();
    out.writeln('How they actually work');
    out.writeln('- ${a.name}: ${a.mechanism}');
    out.writeln('- ${b.name}: ${b.mechanism}');
    out.writeln();
    out.writeln('Choose it when');
    out.writeln('- ${a.name}: ${a.whenToUse}');
    out.writeln('- ${b.name}: ${b.whenToUse}');
    out.writeln();
    out.writeln('The cost you accept');
    out.writeln('- ${a.name}: ${a.tradeoffs}');
    out.writeln('- ${b.name}: ${b.tradeoffs}');
    if (a.pitfalls.isNotEmpty || b.pitfalls.isNotEmpty) {
      out.writeln();
      out.writeln('Where each one bites');
      if (a.pitfalls.isNotEmpty) out.writeln('- ${a.name}: ${a.pitfalls}');
      if (b.pitfalls.isNotEmpty) out.writeln('- ${b.name}: ${b.pitfalls}');
    }
    out.writeln();
    out.writeln(
      'Rule of thumb: run the simpler of the two unless a named requirement '
      'in "choose it when" rules it out - complexity has to buy something '
      'you can point at.',
    );
    return IntellectAnswer(out.toString().trim(), topic: '${a.id}-vs-${b.id}');
  }

  static (String, String)? _pair(String t) {
    // A dot is not a sentence terminator here: it is the dot in 802.11ax, in
    // 10.0.0.1 and in 802.1Q, so ending a side on '.' truncated the very
    // names people compare. Trailing punctuation is stripped afterwards.
    final patterns = <RegExp>[_rx48, _rx49, _rx50];
    for (final pattern in patterns) {
      final m = pattern.firstMatch(t);
      if (m == null) continue;
      final a = _cleanSide(m.group(1)!);
      final b = _cleanSide(m.group(2)!);
      if (a.isEmpty || b.isEmpty) continue;
      return (a, b);
    }
    // "eigrp or ospf" is a comparison only when the whole message is short -
    // a long sentence with "or" in it is a design question for the advisor.
    final orMatch = _rx51.firstMatch(t);
    if (orMatch == null) return null;
    // "should i use ospf or eigrp" is six words and still a direct technical
    // either/or; "should i use a layer 3 switch or router-on-a-stick" is
    // longer and belongs to the advisor, which is what this length cap keeps.
    if (t.split(_rx25).length > 8) return null;
    final a = _cleanSide(orMatch.group(1)!);
    final b = _cleanSide(orMatch.group(2)!);
    if (a.isEmpty || b.isEmpty) return null;
    return (a, b);
  }

  static String _cleanSide(String side) {
    var s = side.trim();
    const prefixes = [
      'what is the difference between ',
      'what is the difference ',
      'what is ',
      "what's ",
      'whats ',
      'which is better ',
      'which is better, ',
      'difference between ',
      'compare ',
      'explain ',
      'tell me about ',
      'the ',
      'a ',
      'an ',
      'is ',
      'are ',
      'between ',
    ];
    var changed = true;
    while (changed) {
      changed = false;
      for (final prefix in prefixes) {
        if (s.startsWith(prefix)) {
          s = s.substring(prefix.length).trim();
          changed = true;
        }
      }
    }
    for (final suffix in const [' fibre', ' fiber']) {
      if (s.endsWith(suffix) && s.length > suffix.length) {
        s = s.substring(0, s.length - suffix.length).trim();
      }
    }
    return s.replaceAll(_rx52, '').trim();
  }

  static NetworkTech? _topicFor(String side) {
    // "stateful vs stateless firewall" names the qualifier on one side and
    // the mechanism on the other; both halves have to resolve to compare.
    final bare = side.trim();
    if (bare == 'stateful') return _topicById('firewall');
    if (bare == 'stateless') return _topicById('packet-filter');
    NetworkTech? best;
    var bestLength = 0;
    for (final tech in networkCatalog) {
      for (final alias in [tech.name.toLowerCase(), ...tech.aliases]) {
        if (alias.length <= bestLength) continue;
        if (_hasPhrase(side, alias)) {
          best = tech;
          bestLength = alias.length;
        }
      }
    }
    return best;
  }

  static NetworkTech? _topicById(String id) {
    for (final tech in networkCatalog) {
      if (tech.id == id) return tech;
    }
    return null;
  }

  // --- single topic --------------------------------------------------------

  static NetworkTech? _bestTopic(String t) {
    final exact = _longestAliasTopic(t, _hasPhrase);
    // Nothing named outright: the same aliases read with a plural and a
    // tense, so "how do acls work" and "what are routers" still find their
    // entry. Second on purpose - an exact name always wins, and a loose one
    // is consulted only when there is none.
    return exact ?? _longestAliasTopic(t, PhraseMatch.has);
  }

  static NetworkTech? _longestAliasTopic(
    String t,
    bool Function(String, String) present,
  ) {
    NetworkTech? best;
    var bestLength = 0;
    for (final tech in networkCatalog) {
      for (final alias in [tech.name.toLowerCase(), ...tech.aliases]) {
        if (alias.length <= bestLength) continue;
        if (present(t, alias)) {
          best = tech;
          bestLength = alias.length;
        }
      }
    }
    return best;
  }

  static bool _mentionsAspect(String t, NetworkTech tech) =>
      tech.aspects.any((aspect) => _hasPhrase(t, aspect));

  /// The fact book's answer to a short reference ask, or null.
  static String? _referenceAsk(String t) {
    if (t.length > 120) return null;
    if (_howOrFaultShape.hasMatch(t)) return null;
    return NetworkingFactBook.answer(t);
  }

  /// A configuration ask or a fault: "how do I set the OSPF cost" is a
  /// configuration, and the entry's commands are the answer; "ospf neighbors
  /// keep dropping" is a fault, with its own ladder. Neither is a reference
  /// question, and neither is a definition.
  static final RegExp _howOrFaultShape = RegExp(
    r'\b(?:how\s+(?:do|to|can|should|would)|configure|commands?|syntax|'
    r'set\s*up|implement|troubleshoot\w*|not\s+working|fails?|failing|'
    r'failure|broken|debug|diagnose|issue|problem|stuck|down|cannot|'
    r'can\x27t|keeps?|drops?|flapping|err-?disabled?|unreachable|no\s+link|'
    r'times?\s*out|timed\s*out)\b',
  );

  static bool _hasPhrase(String t, String phrase) {
    final escaped = RegExp.escape(phrase);
    return RegExp('(?:^|[^a-z0-9])$escaped(?:[^a-z0-9]|\$)').hasMatch(t);
  }

  static String _render(String t, NetworkTech tech) =>
      _renderShape(_shape(t), tech);

  /// One entry rendered for a shape the caller already knows: a follow-up
  /// turn ("why", "give me the commands") chooses the shape, not the words.
  static String renderAs(NetworkTech tech, String shape) =>
      _renderShape(shape, tech);

  static final RegExp _sentenceEnd = RegExp(r'(?<=[.;])\s+');
  static final RegExp _aspectWord = RegExp(r'[a-z]{3,}');
  static const Set<String> _aspectStop = {
    'the',
    'and',
    'for',
    'with',
    'about',
    'that',
    'this',
    'are',
    'its',
    'what',
    'how',
    'why',
    'does',
    'mean',
  };

  /// The sentences of [tech] that speak about [aspect], for a follow-up that
  /// asks about one part of an entry ("and the timers?") when no fact holds
  /// the answer. Null when the entry says nothing about it - the entry is
  /// then not repeated with a different heading.
  static String? aspectSentences(NetworkTech tech, String aspect) {
    final stems = <String>[];
    for (final match in _aspectWord.allMatches(aspect.toLowerCase())) {
      final word = match[0]!;
      if (_aspectStop.contains(word)) continue;
      var stem = word;
      if (stem.endsWith('ies')) {
        stem = '${stem.substring(0, stem.length - 3)}y';
      } else if (stem.endsWith('es') && stem.length > 4) {
        stem = stem.substring(0, stem.length - 2);
      } else if (stem.endsWith('s') && !stem.endsWith('ss')) {
        stem = stem.substring(0, stem.length - 1);
      }
      if (!_aspectStop.contains(stem)) stems.add(stem);
    }
    if (stems.isEmpty) return null;
    final patterns = [
      for (final stem in stems) RegExp('(?:^|[^a-z])${RegExp.escape(stem)}'),
    ];
    final text = [
      tech.summary,
      tech.mechanism,
      tech.whenToUse,
      tech.tradeoffs,
      tech.pitfalls,
      tech.verify,
      ...tech.facts.values,
    ].join(' ');
    var best = 0;
    final scored = <(String, int)>[];
    for (final sentence in text.split(_sentenceEnd)) {
      final trimmed = sentence.trim();
      if (trimmed.isEmpty) continue;
      var hits = 0;
      for (final pattern in patterns) {
        if (pattern.hasMatch(trimmed.toLowerCase())) hits++;
      }
      if (hits == 0) continue;
      if (hits > best) best = hits;
      scored.add((trimmed, hits));
    }
    if (best == 0) return null;
    final chosen = scored.where((s) => s.$2 == best).take(2).toList();
    var out = chosen.map((s) => s.$1).join(' ');
    if (out.length > 700) out = '${out.substring(0, 700)}...';
    final label = aspect.trim();
    return '${label[0].toUpperCase()}${label.substring(1)}: $out';
  }

  static String _renderShape(String shape, NetworkTech tech) {
    final b = StringBuffer();

    if (shape == 'how') {
      b.writeln(tech.summary);
      if (tech.commands.isNotEmpty) {
        b.writeln();
        b.writeln('Configuration:');
        b.writeln(tech.commands);
      }
      if (tech.verify.isNotEmpty) {
        b.writeln();
        b.writeln('Verify: ${tech.verify}');
      }
      if (tech.pitfalls.isNotEmpty) {
        b.writeln();
        b.writeln('Watch out: ${tech.pitfalls}');
      }
      return b.toString().trim();
    }

    if (shape == 'diagnose') {
      b.writeln(tech.summary);
      if (tech.pitfalls.isNotEmpty) {
        b.writeln();
        b.writeln('How it fails: ${tech.pitfalls}');
      }
      if (tech.verify.isNotEmpty) {
        b.writeln();
        b.writeln('Prove it first, read-only: ${tech.verify}');
      }
      b.writeln();
      b.writeln(
        'Change one thing at a time, and re-run the same check after each '
        'change - a second change before the first is verified is how two '
        'faults become one unexplained fault.',
      );
      return b.toString().trim();
    }

    if (shape == 'design') {
      b.writeln(tech.summary);
      b.writeln();
      b.writeln('Use it when: ${tech.whenToUse}');
      b.writeln();
      b.writeln('Trade-off: ${tech.tradeoffs}');
      if (tech.pitfalls.isNotEmpty) {
        b.writeln();
        b.writeln('Design risks: ${tech.pitfalls}');
      }
      _appendFacts(b, tech);
      return b.toString().trim();
    }

    if (shape == 'why') {
      b.writeln(tech.summary);
      b.writeln();
      b.writeln(tech.mechanism);
      b.writeln();
      b.writeln('The trade-off: ${tech.tradeoffs}');
      return b.toString().trim();
    }

    b.writeln(tech.summary);
    b.writeln();
    b.writeln(tech.mechanism);
    b.writeln();
    b.writeln('Use it when: ${tech.whenToUse}');
    b.writeln();
    b.writeln('Trade-off: ${tech.tradeoffs}');
    if (tech.pitfalls.isNotEmpty) {
      b.writeln();
      b.writeln('Watch out: ${tech.pitfalls}');
    }
    _appendFacts(b, tech);
    return b.toString().trim();
  }

  static void _appendFacts(StringBuffer b, NetworkTech tech) {
    if (tech.facts.isEmpty) return;
    b.writeln();
    b.writeln('Key facts:');
    tech.facts.forEach((key, value) => b.writeln('- $key: $value'));
  }

  static String _shape(String t) {
    if (_rx53.hasMatch(t)) {
      return 'diagnose';
    }
    if (_rx54.hasMatch(t)) {
      return 'why';
    }
    if (_rx55.hasMatch(t)) {
      return 'how';
    }
    if (_rx56.hasMatch(t)) {
      return 'design';
    }
    return 'what';
  }

  // --- small shared helpers ------------------------------------------------

  static List<String> _ips(String t) =>
      _ip.allMatches(t).map((m) => m.group(0)!).toList();

  static List<String> _cidrs(String t) =>
      _cidr.allMatches(t).map((m) => m.group(0)!.replaceAll(' ', '')).toList();

  static String? _firstCidr(String t) {
    final cidrs = _cidrs(t);
    if (cidrs.isEmpty) return null;
    return cidrs.first;
  }

  static int? _firstPrefix(String t) {
    final m = _prefixOnly.firstMatch(t);
    if (m == null) return null;
    final prefix = int.tryParse(m.group(1) ?? '');
    if (prefix == null || prefix < 0 || prefix > 32) return null;
    return prefix;
  }

  static int _mask(int prefix) =>
      prefix <= 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;

  static int? _rateBits(String t) {
    final m = _rx57.firstMatch(t);
    if (m == null) return null;
    final value = double.tryParse(m.group(1)!);
    if (value == null) return null;
    final unit = m.group(2)!;
    if (unit.startsWith('g')) return (value * 1e9).round();
    if (unit.startsWith('m')) return (value * 1e6).round();
    return (value * 1e3).round();
  }

  static double? _millis(String t) {
    final m = _rx58.firstMatch(t);
    if (m == null) return null;
    return double.tryParse(m.group(1)!);
  }

  static String _rateLabel(int bits) {
    if (bits >= 1000000000) return '${_num(bits / 1e9)} Gbps';
    if (bits >= 1000000) return '${_num(bits / 1e6)} Mbps';
    return '${_num(bits / 1e3)} kbps';
  }

  static String _num(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    final text = value.toStringAsFixed(2);
    return text.endsWith('0') ? text.substring(0, text.length - 1) : text;
  }

  static final RegExp _configHowToLead = RegExp(
    r'\b(?:how\s+(?:do|to|can)\s+(?:i|we|you)|configure|enable|set\s*up|setup|'
    r'turn\s+on|implement|steps?\s+to|syntax|commands?\s+(?:to|for))\b',
    caseSensitive: false,
  );

  static final RegExp _faultSymptomWord = RegExp(
    r'\b(?:stuck|down|fail(?:ed|ing|ure)?|cannot|can\x27?t|won\x27?t|'
    r'not\s+working|broken|red|amber|orange|err-?disabled?|violation|'
    r'shutting|shut\s*down|drop(?:ping|ped)?|block(?:ed|ing)?|mismatch|'
    r'troubleshoot|fix|debug|why\s+is|issue|problem|error)\b',
    caseSensitive: false,
  );

  static bool _isConfigHowToWithoutFault(String raw) =>
      _configHowToLead.hasMatch(raw) && !_faultSymptomWord.hasMatch(raw);

  static String _bytes(double value) {
    if (value >= 1024 * 1024) {
      return '${_num(value / (1024 * 1024))} MB';
    }
    if (value >= 1024) {
      return '${_num(value / 1024)} KB (${value.round()} bytes)';
    }
    return '${value.round()} bytes';
  }
}
