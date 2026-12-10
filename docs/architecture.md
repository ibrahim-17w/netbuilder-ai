# Architecture

NetBuilder is two processes and one local store:

```
Flutter app (Dart)
  lib/screens, lib/services, lib/models
        |
        | HTTP over 127.0.0.1 only
        v
Python engine (sidecar/pt_autopilot.py)
  planner, executor, Packet Tracer automation, .pkt codec
        |
        v
Packet Tracer / GNS3 / Cisco SSH / AWS (user-selected target)

Flutter app <-> local SQLite (memory, chat, rules, history)
Flutter app <-> OS secure storage (provider keys)
```

The app is useful without the engine: planning, the offline assistant, subnet
math and on-device `.pkt` compilation do not require Python or Packet Tracer.
The engine adds live automation and the desktop autopilot.

## Startup

`main.dart` paints the shell first. A `StartupCoordinator` loads these in
parallel, each with its own deadline:

- `settings.load()`
- `memory.init()`
- `PktBuildJobService.instance.loadHistory()`
- `AppVersion.load()`

A slow keychain or a locked database becomes a visible "reduced startup"
banner with safe defaults. Screens that need memory (chat, saved networks,
memory) listen for the store becoming ready and reload once; they do not
silently stay empty because they mounted first.

The engine is independent of this sequencing. A missing engine is a state the
UI reports, not a launch failure.

## Request path

1. **Interpret and reconcile.** The source-mapped request reader produces typed
   requirements, exclusions and operations. `RequestCoordinator` merges project
   constraints and applies supported edits to a candidate, preserving the prior
   plan when a clause, reference or operation cannot be resolved. Read-only
   questions do not become new design requirements.
2. **Check coverage.** `CoverageChecker` compares exact/bounded inventory,
   names/models, scopes, subnets, service roles and preservation requirements.
   `BuildReadiness` combines this with validation and explicit target support.
   Model, generation, saved-file read-back and live-check capabilities are
   independent; unknown policy support is not assumed.
3. **Assist only when needed.** The configured provider may propose a bounded
   structured interpretation for an unresolved supported edit. Closed-schema,
   source-span, scope, value and exclusion checks run locally, with at most one
   repair. Proposals are revalidated at the coordinator boundary; ordinary
   answer generation cannot execute them. Clear offline requests need no key.
4. **Budget the real request.** `SessionState.mandatoryRequestContext()` retains
   requirements/exclusions, active scope, actions and pending questions.
   `ContextBudget` fits optional history around those mandatory blocks and the
   runtime window. The transport uses the budgeted system text and checks each
   tool round; an oversized mandatory request is refused, not truncated.
5. **Persist and present one outcome.** The plan and `RequestOutcome` share the
   existing session save boundary. `RequestOutcomeCard` renders recorded facts,
   actual diffs, provenance and separate planning/file/live statuses. Corrections
   are explicit turns through the same coordinator, bound to the displayed
   project, revision and fact identity.
6. **Build the bound snapshot.** `.pkt` readiness uses Packet Tracer capabilities,
   not an unrelated chat export target. `BuildActionIdentity` covers project,
   semantic/build revision, requirement digest, site/scope, layout and output.
   The existing job service deduplicates identical active requests and rejects
   conflicting ones; per-run tokens guard late callbacks.
7. **Audit actual saved bytes.** Engine and on-device readers normalize observed
   device, interface/mask, service-flag, link and position evidence. Artifact
   SHA-256 is computed from the same bytes decoded. A missing field is unverified,
   an observed discrepancy is a mismatch, and a replaced file or stale action
   invalidates prior proof while retaining its history. Generator reports and
   live network checks remain separate.

Attachments are data, not instructions. Explicit explain/compare/import/edit/
build-from intent is required. OCR records original-byte identity and uncertainty;
critical unreadable values require confirmation. Packet Tracer imports retain
observed imported provenance rather than relabeling inferred defaults as user
facts or verified evidence. Legacy sessions remain readable without fabricated
provenance.

## Memory and privacy boundaries

- `lib/services/memory_service.dart` owns the SQLite store. It is local and
  per-user; do not put it on a shared network drive.
- `lib/services/settings_service.dart` owns provider settings and the canonical
  loopback check, `SettingsService.isLoopbackEngineBase`.
- Provider keys are read from OS secure storage only when the engine is
  loopback. They are never sent to a remote engine and never written to logs.
- `CredentialRedaction` is the last choke point for error text, diagnostics
  and copied reports.
- `AppDiagnostics` writes a rotating local log under the app support directory
  and installs `FlutterError.onError` plus `PlatformDispatcher.onError`.
  Diagnostics exports include that log and are redacted again by the sidecar.
- Crash-report sharing is opt-in and off by default
  (`SettingsService.shareDiagnostics`). When on, crashes are also copied -
  redacted - into the `FeedbackService` queue in the support directory.
  Nothing is uploaded (there is no NetBuilder server); the queue exists so
  the user can review the count in Settings and share or clear the file
  themselves. Turning the switch off stops queueing immediately.
- The store (schema v16) runs WAL with `synchronous = NORMAL`, an 8 MiB
  page cache, `PRAGMA optimize` on open, and guarded hot-query indexes
  (chat by conversation, builds by project, attempts by project and by
  build, clarifications by question) created idempotently in both the
  fresh-create and upgrade paths.
- Release Android builds keep cleartext traffic disabled. The debug manifest
  may allow local HTTP for development only.

## Learned knowledge (offline replay)

Answers a keyed model gave to a question-shaped ask are kept so the app can
answer offline later. Two tiers, both local:

1. **Exact replay** - `lib/services/learned_answers_service.dart` +
   the `learned_answer` table. "Same question, same answer": the normalized
   question is the key, the answer replays verbatim. Capture is picky
   (refusals, error stubs, out-of-scope asks and computable-fact conflicts
   are never stored), and repetition across independent answers confirms.
2. **Concept knowledge** - `lib/services/concept_knowledge.dart` +
   the `knowledge_concept` table (schema v13). The same learning, filed
   under the THING the question is about via a curated alias dictionary, so
   a differently-worded ask retrieves it with an honest confidence tier:
   alias-anchored hits answer directly, token-overlap hits are phrased as
   qualified, and a question naming two concepts of which only one is known
   is answered partially - the known part explained, the missing part named
   as missing, never invented. Contradicting answers become `conflict` rows
   for the user to resolve in Memory > Q&A; stored knowledge is never
   silently overwritten.

When tokens miss entirely (or only weakly overlap) and the on-device
semantic encoder is installed, dense hits from the vector index may rescue
or rerank the concept answer - always at medium confidence, never
overriding an alias-anchored tier (`ConceptKnowledge.semanticRerank`,
wired in `MemoryService.retrieveConcepts`).

Rules both tiers share: stored answers are TEXT replayed into the chat -
nothing parses or executes them, and nothing feeds them to the planner;
every entry carries its source and verification status, shown in the answer's
provenance line and editable/deletable in the Memory screen; the app never
enables search grounding and never trains on outputs, so retention stays the
user's own local replay with attribution.

## The offline networking engineer

`NetworkingIntellect.answer` is the offline answer engine behind the assistant's
networking expertise. It is deterministic, needs no key and no network, and is
ordered so the most specific reader wins:

1. **Understanding** - `networking_language.dart` reads the sentence as typed:
   symptom phrasing is expanded (never replaced), British spellings and split
   compounds fold onto corpus tokens, tone frames are stripped, spoken prefixes
   and spelled counts become real values. It is idempotent and never rewrites an
   address, a CIDR or a command.
2. **Calculations** - host counts, wildcard masks, size-for-hosts, summary and
   prefix arithmetic are computed, not remembered.
3. **Triage** - `networking_triage.dart` reads the shape of the report before
   the technology: scope (one host, everyone, wireless-only, one VLAN, one
   site), timing (intermittent, periodic, a fixed delay), a named change, two
   symptoms in separate clauses, a pasted syslog line, or a composite scenario
   (connected-but-no-internet, ping-but-no-browse, ping-but-no-service, guest
   portal, one-VLAN-only, link-up-no-traffic). It states what the report
   already rules out and the test that proves the boundary, decodes facility,
   severity and mnemonic before the topic corpus sees the line, and answers
   "where do I start" with scope, layer and time when no named fault fits.
4. **Diagnosis** - `diagnostic_playbooks.dart` answers a named fault with what it
   proves, ranked causes, the read-only command that separates them and the rule
   that stops it recurring. Playbooks outrank definitions.
5. **Design and judgement** - `networking_consultant.dart` sizes and shapes a
   network from a brief (areas, users, sites, services) and answers "should I"
   engineering questions with the trade-off, not a product.
6. **Comparison, facts and concepts** - `networking_catalog.dart`,
   `networking_facts.dart` and the topic render cover definitions, mechanisms,
   trade-offs, commands and exact numbers.

Boundaries are part of the design and are pinned by tests: a build brief with
explicit device counts belongs to the planner; purchase, device selection and
sizing ("is a PoE switch worth it", "which router should I get", "how many access
points do I need") belong to the advisor; a bare definition stays with the concept
layer. `test/senior_networking_battery_test.dart` is the depth contract,
`test/networking_english_test.dart` the phrasing contract and
`test/networking_triage_test.dart` the triage contract.

## The normalization contract

One message crosses several stages, and each owns a different rewrite:

| Stage | Owns | Never does |
| --- | --- | --- |
| `CasualEnglish` | filler words, contractions, the typo and shorthand tables, then the one guarded fuzzy fallback (`FuzzyMatch.correct`: real-word stoplist, first-letter rule, length budgets - a duplicate pass here once rewrote `model` into `modem`, which is why there is exactly one implementation) | touching addresses, CIDRs or interface names |
| `SemanticIntentNormalizer` | network-vocabulary typos, bounded fuzzy correction (len >= 7, unique neighbour, stoplist/real-word guarded; hits surface on `NormalizedTurn.fuzzyCorrections` and in the local log), symptom folding ("no ping" becomes "cannot ping") | rewriting a data token |
| `TextNormalizationPipeline` | Arabic bridging (replace-in-place; shadow-measured at parity with append in `test/arabic_bridge_shadow_test.dart`; spelled/dual counts expanded to digits so brief counts agree across raw/canonical/understood), knowledge typo correction, the `canonical` and `understood` views | discarding the original text |
| `NetworkingLanguage.understand` | symptom expansion, British spellings, tone frames | changing a command |

The raw text is kept beside the normalized one: social turns ("thanks")
normalize to nothing on purpose, so the assistant's social branches read the
lightly cleaned original instead. `test/normalization_contract_test.dart` pins
the stages end to end, including that IPv6 `::` compression survives. The
200-prompt golden benchmark gates overall >= 96% AND every category at
>= 90%, so a single skill cannot rot behind a passing total.

## UI strings and the offline corpus

App chrome is migrating to gen-l10n (`l10n.yaml`, ARB files in `lib/l10n/`,
generated output committed beside them), one surface at a time - the
custom-lab rubric labels (`LabCustomLabels`) are the first. Call sites pick
the locale explicitly with `lookupAppLocalizations`, matching the screens'
existing `arabic` flag, so no `MaterialApp` delegate change is needed.
The offline assistant's corpus (the networking catalog, playbooks and the
Arabic answer twins in `lib/services/`) stays hand-written data - it is
content, not chrome, and the parity tests there guard it. New screens
should put chrome in the ARB files from day one.

## Learning loop

Everything the app learns from a user is local, deterministic and reviewable:

- **Misparse ledger** (`lib/services/misparse_ledger.dart`): a correction is
  stored as wording -> understood -> corrected. The same wording needing the
  same fix three times becomes `proposed`; only a review in the Memory screen
  teaches it into `PhrasingMemoryService`.
- **Learned answers and concepts**: keyed-model answers replayed offline, with
  provenance and confidence tiers (see above).
- **Layout preferences** (`lib/services/layout_preference_service.dart`): a
  saved manual arrangement is remembered per project and merged into later
  plans and build payloads; explicit positions always win.
- **Export**: `ChatExportService` (format v2) lifts the ledger out of `prefs`,
  adds convergence stats and a `findings` worklist (misparses, unanswered
  questions, failed builds with corrections) so an external agent can act on
  the same evidence the app kept. `tool/findings_to_fixtures.py` mines those
  findings into `test/fixtures/misparse_findings.json`, gated by
  `test/misparse_findings_regression_test.dart`: every mined wording must
  keep misparsing (a stale case means the app learned it - promote it to a
  permanent test and regenerate).

## Code map

| Area | Where |
| --- | --- |
| App shell, routing, startup | `lib/main.dart`, `lib/services/startup_service.dart` |
| Plans and validation | `lib/models/network_intent.dart` (+ `lib/models/network_intent_nodes/kinds/security/advice.dart` parts), `lib/services/validator_service.dart` |
| Chat and context | `lib/screens/chat_screen.dart` (+ `lib/screens/chat/` parts), `lib/widgets/chat_action_card.dart`, `lib/widgets/chat_context_report.dart`, `lib/services/chat_service.dart`, `lib/services/context_budget.dart` |
| Request understanding | `lib/services/request_understanding/` (coordinator, normalizer, merger, coverage, artifact evidence, model proposals), `lib/models/request_*.dart` |
| Offline assistant | `lib/services/offline_assistant_service.dart` + `lib/services/offline_assistant/` parts, `lib/services/offline_topic_registry.dart` |
| Topology preview and layout | `lib/screens/topology_preview_screen.dart`, `lib/widgets/topology_canvas.dart`, `lib/services/layout_engine.dart`, `layout_intent.dart`, `layout_preference_service.dart` |
| Provider transport | `lib/services/ai_provider.dart`, `lib/services/provider_chat_service.dart` |
| Engine model calls | `sidecar/model_gateway.py` (in-process Respan Gateway), `sidecar/pt_autopilot.py` (`_llm_request`) |
| Offline networking expertise | `lib/services/networking_intellect.dart` + `networking_language`, `networking_catalog`, `networking_facts`, `diagnostic_playbooks`, `networking_triage`, `networking_consultant`, `phrase_match` |
| Local memory | `lib/services/memory_service.dart` |
| Training export | `lib/services/chat_export_service.dart` |
| On-device `.pkt` | `lib/services/pkt/` (codec, template library, builder, `pkt_capture_analysis`), `sidecar/pkt_template_build.py` |
| Python engine | `sidecar/pt_autopilot.py` (HTTP routes, planner, executor, automation), `sidecar/pkt_network_audit.py` (offline `.pkt` audit), `sidecar/pkt_files.py` + `sidecar/shots_evidence.py` (extracted file/evidence leaves) |
| Packaging and CI | `packaging/`, `.github/workflows/ci.yml` |

`chat_screen.dart` and `pt_autopilot.py` are still large. The decomposition
direction is leaf-first, one seam at a time behind the existing suites:
the chat screen's parts now live in `lib/screens/chat/`, the offline
assistant's in `lib/services/offline_assistant/`, and the intent model's
sub-models (nodes/links, device kinds, security intent, advice reader) are
part files beside `network_intent.dart` - the `NetworkIntent` class body
itself (~6k lines) stays whole because a class cannot be split across
parts. The sidecar has extracted `pkt_network_audit.py`, `pkt_files.py`
and `shots_evidence.py` as leaves with thin `_pkt_*`/`shot_*` wrappers, so
call sites and tests keep their names. The remaining sidecar split covers
`routes/`, `planner/`, `executor/`, `catalog/`, `llm/` and `pkt/`, one
extraction at a time, without changing the CLI or process behavior.

## The two .pkt builders: the canonical side

Generated `.pkt` files are built twice over - in Dart
(`lib/services/pkt/`) and in Python (`sidecar/pkt_builder.py`) - kept
honest by the cross-compiler parity suites
(`test/pkt_cross_compiler_parity_test.dart`,
`test/pkt_engine_parity_test.dart`). The decision, recorded now so the 2x
cost is a choice rather than an accident:

- **Dart is canonical for generating `.pkt` files.** It ships on every
  platform including Android, where no engine exists, and it is the
  builder the on-device export, lab starters and preview all use.
- **Python stays for engine-side work**: `pkt_generate` on the desktop
  engine, codec/decrypt verification in audits, and template harvesting
  (`pkt_template_build.py` reads real Packet Tracer saves). The templates
  those tools produce remain the single source in
  `sidecar/pkt_templates/`, consumed by the Dart builder.
- New device/catalog features land in Dart first and are ported to Python
  only when an engine workflow needs them; the parity suites fail the
  build when the two drift on a covered scenario.

## Tests

- `flutter test` - app unit, widget and golden tests. The understanding contracts
  are pinned by `test/offline_topic_routing_matrix_test.dart`, 
  `test/normalization_contract_test.dart`, `test/understanding_robustness_probe_test.dart`
  and `test/offline_robustness_regression_test.dart`; evidence and attachment
  boundaries by `test/request_understanding/`; performance canaries by
  `test/dart_perf_gates_test.dart` and `test/performance_budget_test.dart`; and
  the local training-export format by `test/chat_export_service_test.dart`.
- `flutter analyze --fatal-infos` - analyzer gate.
- `dart format --output=none --set-exit-if-changed .` - formatting gate.
- `cd sidecar && python -m pytest -q` - engine tests.

CI runs the app suite and a release build on Linux and Windows, the sidecar
suite on Linux and Windows, a debug APK on pull requests, and a signed APK
for `v*` tags.
