subject: NetBuilder still needs improvements (2026-12-07)

This stands on the earlier recommendation round plus the 2026-12-07 training export (app 1.2.1+5, Android, 6 conversations / 36 messages / 2 files, local-only, no uploads). The export confirms the earlier findings and adds two message-level regressions to close first.

Already raised, still open, and still the highest-leverage items:
1. Misleading null-safety copy in the app’s own words.
2. Dangling NetworkLogger test with no real implementation.
3. Roadmap language that reads like Phase 5 revisits a finished Visual Network Builder.
4. OpenClaw sidecar listed but not wired into config/skills.json or config.toml.

A few gaps map directly to what the app actually supports today, so I would reword them rather than treat them as missing features:
- The product does have a topology preview / topology viewer and canvas work, so the roadmap should point there instead of implying a “Visual Network Builder” is still ahead.
- Guided labs live under Practice Labs, so that wording should be the visible name, not a different “visual builder” concept.

New issues from the training export that should be fixed before the next release:
5. AAA / AA server copy is inconsistent. The brief language and the guidance around server roles need one consistent spelling and one clear capability note, because the export repeatedly shows the user writing “aaa server” / “aa server” and the app having to interpret it.
6. Two real regressions in the current answer path, both already captured in `test/export_regression_2026_12_04_test.dart`:
   - “Split into VLANs” still reads as a layout request in places; segmentation wording needs a cleaner split from layout wording.
   - When the plan blocks nothing, `explainPlanRepair` still reaches for open clarification questions instead of a clean “nothing blocks the build / just build it with defaults” answer. The test expects that clean fallback.

Lower priority, still worth doing soon:
- Publish the rest of the request-understanding acceptance checklist that is still unchecked (T09–T15). The docs are explicit that these are future behaviors, so the next implementation pass should close them in order.
- Tighten the roadmap docs so they do not imply phases that are already effectively done.

What I would not touch yet:
- Anything that would change behavior around secrets, engine loopback, or the fail-closed autopilot without a specific defect in front of me.

If you want this turned into a short task list, the order is: fix the two answer regressions and AAA server wording first, then fix the roadmap / capability wording, then close the NetworkLogger gap and the sidecar config wiring.

## Status after the 2026-12-08 pass

Resolved in this working tree:
- The two answer regressions (VLAN-split wording, explainPlanRepair with nothing blocking) and the AAA account wording are covered by test/export_regression_2026_12_07_test.dart, which passes.
- The roadmap no longer claims a pending "Visual Network Builder", and no dangling NetworkLogger test or unwired OpenClaw sidecar entry remains in the tree.
- T09/T10/T11 code is present and wired; focused tests now cover coverage checking and artifact evidence.
- T13's proposal validator and T14's attachment-intent reader have focused tests.
- The misparse ledger reports convergence (repeats after a lesson), and the Memory screen shows it.
- The pilot scorecard accepts optional understanding metrics and the summarizer reports them.
- The topology preview has Packet Tracer-style direct manipulation: marquee select, align/distribute/snap, snap-to-grid, cable inspection/editing, right-click device menu, searchable device list, label/grid toggles, zoom percentage and keyboard shortcuts.
- The limits answer now says what the assistant does instead of confessing a coverage gap.

Still open:
- T15: the full release acceptance and the manual Packet Tracer/Android checks; the automated suite passing is not those checks.
- A live provider smoke test; model assistance is still verified with deterministic fakes.
- A real pilot with people, to fill the scorecard rather than define it.

### 2026-12-08: messy-input pass

- The 131-input probe (test/understanding_robustness_probe_test.dart) found and the fixes closed: noise turning into a lab description, fault reports getting a plan dump, a stale plan contradicting an explicit brief without warning, bare thank-you/greeting handling, model-name identity questions, help requests getting the scope decline, and cable questions answered as device comparisons.
- "no ping" now folds onto "cannot ping", so the existing troubleshooting ladder opens instead of an ICMP lecture.
- Mixed Arabic fault phrases ("??????? ?? ???? IP") now reach the existing DHCP answer.
- The scratch probe tests were renamed from *_test.dart to *_probe.dart so they no longer run in the suite (content kept).
- The two remaining skipped tests are environment-conditional (sample-lab folder / Python or launcher availability), not failures.

### 2026-12-08: polish wave

- The remaining probe fragments now reach their own topics: OSPF areas ("area 0"), one-CIDR subnet facts ("what is ip 192.168.1.1/24"), a down interface opens the troubleshooting ladder, and "router keeps rebooting" is answered by the device-reload playbook instead of the PoE one.
- The runtime-window notice has a direct Settings action; long-press opens the device menu where a right-click is unavailable.
- An RTL + 1.6x text-scale widget test found a real RenderFlex overflow in the topology toolbar; the leading tag row now wraps.
- Added a parser fuzz test, a 300-device canvas smoke test, and a RequestOutcomeCard test for the new Assumed section.
- Docs: docs/memory-and-verification.md explains memory layers, context windows and verification levels; CONTRIBUTING documents the environment-conditional skips.
- The six formatter exceptions from the roadmap note are already clean in this tree (dart format reports 0 changed).

### 2026-12-08 follow-up (recommendations pass)

Done:
- Topic routing matrix (30 topics) is now a test. It caught a full corporate brief being answered as a subnet question; `_subnetFacts` now requires one CIDR, a short message, no build verbs and no second CIDR.
- Normalization contract test is pinned end to end. It found a real defect: `CasualEnglish` collapsed `::`, so `2001:db8::1/64` became `2001:db8 1/64`. Colon runs are no longer treated as repeated punctuation.
- Topology preview mode booleans are one `_PreviewMode` state machine (`view/edit/connect/remove/group`) with mode-exclusivity, phone-width and RTL+1.6x text-scale tests. The RTL test found and fixed a toolbar overflow.
- `RequestOutcomeCard` now shows an explicit Assumed section.

Still open, deliberately not forced:
- Arabic bridge replace-in-place: a risky refactor of mixed-language normalization; phrase coverage was improved instead (router/IP fault, no-ping forms).
- Monolith extraction: needs one dedicated PR per seam, not a mixed change.
- `parseSimple` profiling: measured at roughly 0.2s on adversarial input, worth a benchmark before optimizing.
- Packaging clean-VM/upgrade checks: need a built installer and a clean machine.

### 2026-12-08: learning and layout wave

- Coverage: `attachment_grounding` and `network_block_service` now have focused tests (both were at 0%). The tests found and fixed two real bugs: deleting a saved block was case-sensitive while saving replaced case-insensitively, and a `system:` line inside OCR text was not treated as an embedded directive because of a misplaced word boundary.
- Layout: added `site-blocks` and `rack` styles with their labels, blurbs, phrases and reader entries. The existing "no two drawings are the same picture" test now covers all 20 styles.
- Learning from users: the topology preview remembers a project's saved arrangement and merges it into later plans for devices that still exist (explicit plan positions always win).
- The training export is version 2: it now lifts the misparse ledger out of `prefs` (which is otherwise excluded), adds convergence stats, and builds a `findings` worklist (misparses, unanswered questions, failed builds with corrections) for an external agent.
- Not done: actual on-device model training. The app learns deterministically (phrasing memory, learned answers, preferences, repair history); it has no trainable model, and the export is the honest bridge to one.

### 2026-12-09: improvements pass

Done:
- Near-miss answers: serial link/clocking, gateway-not-pingable, inter-VLAN ping, hub/switch/router, bare `ping <ip>`, `ip confg`. Pinned in the routing matrix.
- Arabic bridge now appends a canonical phrase as a unit, so "pc ?? ?? ping" bridges to a contiguous "cannot ping" and reaches the Arabic ping ladder. Full replace-in-place is still open.
- Toolkit action runners (e.g. Subnet calculator, ACL helper) are executed in a widget test with a fake push, so the registry's buttons are no longer metadata-only.
- The activity receipt in the transcript can be dismissed.
- The chat screen passes a 1.6x text-scale test; the topology preview already passes phone width and RTL.
- Performance budgets added with measured numbers: parseSimple 46ms, 500-device layout 11ms, 400-turn context plan 90ms.
- A remembered arrangement now reaches the build payload (PacketTracerAdapter.autopilotPlan), not just the editor; a chosen style or explicit position still wins.

Still open:
- Full Arabic bridge replace-in-place.
- Runner coverage for the remaining chat actions and the large screens (integration-level).
- Accessibility sweep of the remaining screens.
- Topic registry and monolith extraction (one dedicated change each).

### 2026-12-09: second improvements pass

- The topic routing matrix is now data: `lib/services/offline_topic_registry.dart` owns the 36 topic contracts, and the test iterates the registry (intent + a phrase from the right answer), so a new matcher cannot steal a topic unnoticed.
- `docs/architecture.md` was refreshed with the normalization contract, the learning loop and the current code map.
- Accessibility: the Settings and Memory screens pass 1.6x text-scaling smoke tests; the chat and topology preview were already covered (phone width, RTL, text scale).
- The Dart performance gates now measure best-of-N after a warm-up instead of a median, so a loaded full-suite run cannot flake a canary while a real regression still fails it.
- Still open: the full Arabic replace-in-place rewrite, extracting `chat_screen_actions`, and the big-screen integration workflows.

### 2026-12-09: P1/P2 continuation (review follow-up)

Done this pass (working tree, uncommitted - see P0 checkpoint):
- P1 (win32 6 coordinated upgrade) was already in the tree: `file_picker` 13, `share_plus` 13, `package_info_plus` 10, `flutter_secure_storage` 11, plus `cryptography` for the backup work. Verified by a clean `flutter analyze`.
- P1 (monoliths): `network_intent.dart` sub-models extracted into part files (`network_intent_nodes/kinds/security/advice.dart`, verbatim move, same library). The `NetworkIntent` class body itself (~6k lines) cannot be part-split. Python: `_pkt_*` file helpers extracted to `sidecar/pkt_files.py` behind thin wrappers, following the `shots_evidence.py` pattern; new `test_pkt_files.py`. `pt_autopilot.py` routes/planner/executor/llm clusters remain future seams.
- P1 (canonical builder): decision recorded in `docs/architecture.md` - Dart builder is canonical for `.pkt` generation; Python builder stays for engine-side generation/verification and template harvesting; parity suites enforce it.
- P2 (accessibility): canvas semantics + tests were already in the tree. Audit confirmed every icon-only button (incl. named constructors, popup menus, FABs) already carries a `tooltip:`; `test/accessibility_audit_test.dart` now locks that in.
- P2 (opt-in feedback): new off-by-default `shareDiagnostics` setting + `FeedbackService` redacted local queue, wired through `AppDiagnostics.crashReporter`; Settings panel with queue count, share (system sheet) and clear. Nothing auto-sends. `test/feedback_service_test.dart` pins off-by-default, redaction, immediate opt-out, cap and clear.
- P2 (encrypted exports): `EncryptedBackupService` + dialog were in the tree but the export button was never wired (analyze failed on the dead method). Button added beside plain export in Memory > Tools; this also restored a clean analyze.
- P2 (l10n): gen-l10n scaffolded (`l10n.yaml`, ARB in `lib/l10n/`, generated output committed, `flutter_localizations` + `intl` added). First migrated surface: custom-lab rubric labels (`LabCustomLabels`, byte-identical EN/AR wording). Full chrome migration and the Arabic corpus hand-twinning remain future work.

Still open:
- P0: checkpoint/commit the working tree (now larger), fill the pilot scorecard with people, add the 1.2.1 CHANGELOG entry.
- Remaining monolith seams: `NetworkIntent` class body, `pt_autopilot.py` clusters.
- l10n: migrate remaining screens' chrome surface by surface.

### 2026-12-09: user-understanding pass (all five recommendations)

Done this pass (working tree):
- Misparse -> test factory: `tool/findings_to_fixtures.py` mines training-export findings into `test/fixtures/misparse_findings.json` (deduped, repeat offenders first, unanswered questions summarized as corpus gaps); `test/misparse_findings_regression_test.dart` gates that every mined wording still misparses and every corrected brief still parses (stale = learned = promote). Factory has its own pytest.
- Golden benchmark gating: per-category 90% floor added (overall >=96% and scope-gate 100% retained), report written to `build/golden-benchmark.txt`. The probe already gates invariants in-suite.
- Fuzzy reporting on the EXISTING guarded layers: an first attempt put a new fuzzy pass in `CasualEnglish.normalizeToken`, which broke real contracts (`model`->`modem` invented devices in inventory briefs: 48->51 nodes; `print`->`point`; `thank`->`thanks` broke filler stripping). Reverted: `CasualEnglish` stays tables-only, and hits from the two real stages (`SemanticIntentNormalizer._fuzzyCorrect`, `KnowledgeIndex._correct` - real-word stoplists, first-letter and budget guards) now surface on `NormalizedTurn.fuzzyCorrections` and in the local diagnostics log when installed. Lesson: check for an existing layer before adding one.
- Arabic bridge finished: `bridgeReplace` (replace-in-place, shared phrase map) shadow-measured against append over golden AR categories (20/20 tie), fault matrix (8/8 tie), zero divergences; pipeline now uses replace-in-place, `bridge()` append retained for follow-up aspect handling. `test/arabic_bridge_shadow_test.dart` pins parity + idempotency.
- Semantic rerank: `ConceptKnowledge.semanticRerank` (pure) + wiring in `MemoryService.retrieveConcepts` (encoder-installed only, never overrides alias tiers, medium confidence). Pinned by `test/concept_semantic_rerank_test.dart`.
- Bonus fix from the golden gate: "can ping ip address but cannot open websites" (and 'ping works but the browser does not') now reach the DNS ladder - broadened `_pingButNoBrowse` with a ping-clearly-fails guard, and the flow opener no longer claims that named state. Golden benchmark: **200/200**.

Still open:
- P0 checkpoint + pilot (real scorecard data should pick the next fixes).
- Mine a real export into fixtures once a pilot export exists (factory ready).
- Fuzzy-hit promotion into the typo tables from diagnostics logs (hits are collected; promotion is manual for now).

### 2026-12-09: understanding round two (all five + humor + DB)

Done this pass (working tree):
- `FuzzyMatch.correct` wired as the `CasualEnglish.normalizeToken` fallback (the one guarded implementation; real-word stoplist gained `route/routes`, `print` family, `could/would/should/shall`, `firmware`, `vxlan`, `dscp`, `models` after each produced a live false positive - `firmware`->`firewall` rerouted a change-correlation, `could`->`cloud` via skeleton match). Planner-stage hits report through the same pipeline sink.
- Symptom folding: tried additive fault folds in `CasualEnglish.canonical` (keep original words + append trigger), then REVERTED after the full suite showed the cost: retrieval precision dropped (broadcast-storm routed to the generic loop entry instead of RSTP, exact-trigger contracts broke) and idempotency broke on overlapping keys. The browse-token loss is instead covered by the widened `_pingButNoBrowse` patterns accepting canonical tokens. `clock rate` still joined `matchStart`'s named-target guard (that part was needed under both semantics).
- Arabic briefs: spelled numbers (واحد..عشرة + dialectal) and duals (راوترين→2 routers, سويتشين, جهازين...) expand to digits in both bridge paths; أجهزة كمبيوتر/كمبيوتر/طابعة/هاتف mapped. `test/arabic_brief_parse_test.dart` pins raw==canonical==understood counts. Also fixed: `_uncovered` clarification branches now add the Arabic lead for Arabic turns (dual expansion had routed a fault report into the English clarification).
- Trigram middle rung in concept overlap (`_overlapBest`): character-trigram recall at 0.85 discount beside exact tokens, same medium ceiling, cached per row. No model download needed for morphological paraphrases.
- Vocabulary consolidation: `SemanticIntentNormalizer` vocabulary now unions `FuzzyMatch.terms`; `KnowledgeIndex._allCorrectable` seeds from the same source through its existing filters. License: `test/fuzzy_vocabulary_consolidation_test.dart`.
- Witty declines: `ScopeGate.declineFor` now opens with a category-matched line (math/code/writing/roleplay/general, deterministic by text) over the same helpful body; Arabic opener added. Banned-phrase sweep pinned by `test/off_topic_humor_test.dart`.
- DB (schema v16): `synchronous=NORMAL` + 8MiB cache + temp_store=MEMORY under WAL, `PRAGMA optimize` on open, hot indexes for attempts(buildId) and clarification_answer(question_id,id) via the guarded `_createHotIndexes` in both create and upgrade paths. `test/memory_hot_indexes_test.dart` pins fresh/upgrade/legacy behavior.

Still open:
- P0 checkpoint + pilot (unchanged).
- Promote fuzzy hits from diagnostics logs into tables (manual for now).
- l10n surface-by-surface migration (unchanged).

### 2026-12-09: subagent audit fixes

Two read-only audits (fuzzy false positives across the corpora; Arabic count-expansion edges) produced verified fixes:
- `FuzzyMatch._realWords` gained 41 corpus-verified collisions: `table`->`tablet` (n=215 in catalog/playbooks), `filter`->`fiber`, `target`->`tablet`, `sender`->`server`, `spoofing`->`spanning`, `survey`->`server`, `status`->`statics`, `modern`/`modes`->`modem(s)`, `scanning`->`spanning`, skeleton-only `dense`/`denies`->`dns`, `medium`->`modem`, `cold`/`collide`->`cloud`, plus honestly/honest (filler breakage), subject/subset->subnet, stacking, servfail, pointer, wireline, closed, station, states, serves, severe, truck(s), asap.
- `_expandArabicCounts` rewritten: exact-match before conjunction stripping (bare واحد was a dead key), hamza/ة/diacritic folding, compound pass (خمسة عشر=15, أحد عشر=11, خمسة وعشرين=25) before single tokens, countable-noun gating for spelled numbers (fractions/partitives/frequencies untouched), lexical exceptions (الاثنين Monday, الست, وست West), whitespace-safe tokenization (tabs/CRLF lists), wider dual coverage (جهازان, كمبيوترين, سيرفرين...), and جهازين+توجيه/لاسلكي mechanism compounds. Pinned in `test/arabic_brief_parse_test.dart`. Remaining known gap: the raw planner lexicon still does not compound spelled numbers end-to-end (canonical view carries the summed digit; planner polish is separate work).

### 2026-12-09: round three (checkpoint + subagent workstreams)

- Checkpoint committed before new work (code+tests, then docs).
- Parser Arabic compounds fixed at the root: accusative `جهازا` in `_phraseBridge`, `جهازين توجيه/لاسلكي` mechanism compounds, nominative tens + `اربعه` in the compound tables. Raw == canonical == understood counts pinned absolutely (15/25/11 PCs, 2 routers).
- Networking depth: six new playbooks (BGP dampening, EtherChannel PAgP/LACP mismatch, IP SLA track not triggering, serial keepalive failure, storm-control drops, PVLAN promiscuous misconfig) + registry contracts; neighbours that already covered candidates (NAT exhaustion, PoE budget, BPDU guard, DHCP snooping trust, interface errors, STP root, OSPF DR, VTP, HSRP/VRRP mismatches via `fhrp-failover`) were verified and left alone.
- `tool/fuzzy_hit_report.py`: aggregates `fuzzy-token` diagnostics lines into ranked `_typos` candidates (>80% consistency bar, ambiguous pairs held for review) with a paste-ready Dart snippet option. 12 tests.
- `test/arabic_convertibility_test.dart`: lookalikes (مستشفى, السبت, الاثنين, الست, وست), non-count spelled uses, and definite-dual acceptance pinned; no discrepancies found.
- Interface tidy (spacing only): Memory diagnostics panel gaps aligned; Settings sync-error text gets the standard s8 gap. No strings/logic touched.
- Definite-dual conversion documented as accepted behavior in the bridge.

Still open:
- P0 pilot/T15 (unchanged, deliberately not this round).
- l10n next surfaces (Memory backup panel proposed).
- Next monolith seam: Python diagnostics/journal cluster.
- Run `tool/fuzzy_hit_report.py` on a real diagnostics export once one exists.

### 2026-12-10: round four (user export fixes + limit raise + APK)

From a real user export (7 conversations, Android):
- Layout selector freeze fixed: grid thumbnails paint label-free inside RepaintBoundaries, batch thresholds lowered (58-device plans open with one tile), batch reveals compute after the tap-feedback frame.
- `floors -> flood` false positive stoplisted (`floor`/`floors` in `FuzzyMatch._realWords`, protecting all three fuzzy stages); `foz -> fix` added to the curated typo table. The promotion tool was verified against this export's log (2 hits, both the historical pair).
- Arabic code asks (بايثون/تابع/dialects) now decline with the Arabic opener instead of falling into the brief clarifier; English decline body shortened after the opener.
- Lab lines localized: `_withLabLine` and the continuity opening take the Arabic lead on Arabic turns; vague Arabic builds (`ابني لي شبكة افتراضية`) enter clarification instead of the VLAN lecture.
- Clarification: answered slots (counts/routing/VLANs from the parsed plan) are no longer re-asked and stale pending ids no longer resurrect; "make them N devices" binds as a TOTAL with PCs recomputed (including bare totals against a standing plan); clarification corrections now write misparse-ledger rows (the export's ledger was empty, starving the findings factory).
- Device limits: generation bound unified at 120 (offline canonical builder; 112-device precedent opens in PT). The 50 bound remains only as live-placement guidance. Repair answers and `_blocking` validate on the offline path; oversized replies offer a "Make them 120 devices" trim chip instead of repeating a refusal. This kills the 58-device dead-end loop from the export.
- APK: release build fixed (Gradle caches poisoned by concurrent runs; `builtInKotlin=false` pinned with reason documented - `flutter_secure_storage` 11.2.0 breaks under built-in Kotlin/AGP 9). Built `dist/NetBuilderAI-Android-1.2.1+5-release.apk` (176 MB, debug-signed locally - no release keystore on this machine).

Still open:
- Version bump for distribution (1.2.2+6 proposed) + release signing key for in-place updates.
- P0 pilot/T15, l10n next surfaces, Python diagnostics/journal seam (unchanged).

### 2026-12-11: round five (designs, cables, knowledge, pkt accuracy)

- **Canvas is Packet-Tracer-faithful now:** table-driven cable styles (fiber PT blue dashed, serial dark dashed + DCE clock tick, crossover red-brown dashed, console thin light-blue) over orthogonal elbow routing with edge anchors; highlight/trace share the same geometry; tap hit-testing follows the elbows. VLAN and site zones render as labeled translucent regions (subnet suffix only when unambiguous).
- **Layout families:** the 20 styles are grouped under Hierarchical / Flat & circular / Fabric & WAN / Places with a gallery filter; style ids unchanged (notes/build compatible). Conditional tier-snap (median-row lift when the slot is free, column snap for layered/split) mirrored Dart↔Python with `LAYOUT_REVISION` 6; pinned fixtures unchanged, snap-moving cases pinned by mirrored property tests.
- **Cable choice in preview:** per-link cable-type picker (catalog-valid kinds per endpoint pair) + serial DCE end choice, persisted through the intent plumbing into the build payload (widget tests assert the payload step).
- **`.pkt` reading/grading accuracy:** Dart↔sidecar parity pinned on all 11 fixtures (devices/links/configs). Fixed: serial cable-kind fallback (medium), VLAN-database attribute form folding (sidecar `vlans()` is blind to it — pre-existing, Dart now correct), and `_LanAddressedCheck` counting transit-only addresses (demo-lab correctly grades 20/100). Grading verdicts pinned exactly per fixture (dhcp-incomplete 45 {dhcp-pool, hosts-dhcp}; trunk-implicit-all 100 by rubric intent).
- **Knowledge depth round two:** six more playbooks (BGP private-AS advertised, PPPoE discovery, OSPF authentication mismatch, STP BPDU filter, 802.1X guest-VLAN fallback loop, RA Guard dropping legitimate RAs) with registry contracts; candidates already covered were verified and left alone.
- **Release 1.2.2+6:** version bumped across pubspec, fallbacks, Windows resource, in-app changelog; CHANGELOG backfilled for 1.2.1 and the version-contract test now covers CHANGELOG.md.
- Three independent validators (canvas/layout/preview, pkt/grading, understanding sweep) all SHIP; pin gaps they found (firmware/could direct pins, pipeline-understood traps) closed.

Still open:
- Release signing key for in-place APK updates (local builds stay debug-signed).
- Exact-coordinate cross-language golden for snap-moved wrapped rows (parity currently via mirrored property tests).
- Serial→non-serial `dce` clearing lacks a widget-level pin (code-evident).
- P0 pilot/T15, l10n next surfaces, Python diagnostics/journal seam (unchanged).

### 2026-12-11: round six (post-redesign improvements)

Done (working tree, on top of the redesign checkpoint `4550229`):
- **Arabic l10n surface migration**: app-locale setting (`system/en/ar`, mirroring themeMode) wired into MaterialApp with delegates; destination titles/short titles, AppBar tooltips, Memory header/banner/tabs, Settings section list/headers and a Language picker in Appearance now come from ARB (`flutter gen-l10n` output committed). Remaining surfaces (Settings panel subtitles, destination descriptions, AiPill) still English by design of the phased migration. Note: picking Arabic flips the app to RTL; bare-mounted test harnesses fall back to English via `l10nOf`.
- **Learner progress dashboard** on the Practice landing: guided (best attempt, not latest), break-fix, graded challenges, practice-exam history (folded in via `PracticeExamStore.history()`) and total attempts, with a next-action recommendation (continue guided lab → exam-recommended lab → weakest challenge → next break-fix). No new storage.
- **Fuzzy-hit promotion in-app**: `lib/services/fuzzy_hit_promotion.dart` mirrors `tool/fuzzy_hit_report.py` (same thresholds); Memory → Learning lists candidates mined from the local diagnostics log with safe (>80% consistent) vs review badges and a copyable Dart snippet. Nothing writes the typo table at runtime.
- **HTML engineering report**: 6th bundle format (standalone printable file with inline SVG topology + inventory/IPAM/cabling tables, secret-redacted), in the docs dialog and as a Toolkit exporter tile. PDF deliberately not added (needs a binary pipeline + dependency).
- **APK signing guard**: `packaging/verify_apk_signing.ps1` fails debug-signed APKs (verified against dist/: both local builds are in fact debug-signed); tagged CI now verifies the signer DN is not the debug cert before upload. The keystore material itself is still the owner's to provision — Gradle/CI wiring already existed.
- **Dead code removed**: `ActivityTodoBar` (defined + tested, never instantiated; the in-transcript ActivityPanel is the deliberate replacement) and its test.
- **Python seam extracted**: the journal aggregate/rows/rotate/experience/diagnostics cluster (~430 lines) moved from `pt_autopilot.py` to `sidecar/journal_store.py` behind call-time-global thin wrappers (tests that monkeypatch `pt.JOURNAL_FILE`/`_journal_rows` still bind). New `test_journal_store.py` pins incremental == rebuilt aggregate. Full sidecar suite: 657 passed, 7 skipped. Two `test_auto_learning` failures appear only when `test_learning_loop.py` runs first — verified identical on the unmodified tree (pre-existing order dependence, not the extraction). The blockers cluster remains as the follow-up slice.
- **T15 protocol documented**: `docs/runtime-checks-t15.md` scripts the AAA / inter-VLAN / serial-clocking runtime checks and the live-provider smoke that headless work cannot perform.

Checked and deliberately not done:
- Template harvest: all 11 in-repo `.pkt` samples contain only copper/serial links - no wireless/coax candidate exists in-tree; a new link template needs a PT-authored save from outside the repo.
- Live PT runtime checks and the people pilot: Packet Tracer 9.0.0 is installed on this machine, but GUI runtime proofs and recruited pilot sessions are human-in-the-loop by nature; the protocol above makes them one sitting.

Still open:
- Provision the release keystore + GitHub secrets (four `ANDROID_*` secrets); local builds stay debug-signed until then.
- P0 pilot with real people; mine their export into misparse fixtures when one exists.
- l10n: remaining Settings panel subtitles and destination descriptions (registry refactor), AiPill.
- Python seams: blockers cluster (`_compute_blockers` etc.) is the next journal slice; LLM/CLI-compile clusters after that.
- Exact-coordinate cross-language golden for snap-moved wrapped rows; serial→non-serial `dce` widget pin.

### 2026-12-12: round seven (Packet Tracer workspace pass)

Goal: make the preview behave like Packet Tracer's workspace (the long-term target is a PT-class workspace on the phone with the chat assistant attached), reusing the existing canvas/catalog/reasoner rather than rebuilding them.

Done (working tree):
- **Link-state lights**: `ptLinkEndState` computes per-end up/down/unknown from addressing (router/firewall end unaddressed = down; switch/host ends make no claim, DHCP hosts stay neutral) plus an observed-shutdown set; painter draws green dot / red triangle at the cable-end spots in both preview and viewer. Viewer passes decoded `isShutdown` interfaces (canonicalised). `test/pt_link_state_test.dart` pins the rules.
- **Unified device panel**: tapping a device in preview view mode now opens the same kind of panel as the viewer sheet - glyph header, interfaces with link states, generated CLI (`PacketTracerAdapter.deviceConfigs`) with a ConfigExplainer "explain this configuration" section (hosts show endpoint IP settings instead), Edit/Tace actions, and Ask NetBuilder quick-action chips (viewer role actions ported) that push a prefilled chat. Viewer sheet gained the same explain tile for saved configs.
- **Bottom PT palette** (edit mode): connections toolbar (Auto-Connect bolt + every template-available cable kind drawn in its workspace colour) and device-category tiles with real glyphs. Picking a cable enters connect mode with that kind pending: the next two taps wire directly via `_tryDirectConnect` when a free compatible pair exists (editor opens only when none fits - existing flows/tests unchanged). Picking a device arms tap-to-place (`_PreviewMode.place`, workspace tap seeds the node at the snapped position, stays armed until Done/Esc).
- **Simulation mode**: the packet envelope now flies the active hop's elbow at 50ms ticks (~700ms/hop, pause freezes mid-hop) via new `packetLink`/`packetProgress` painter params; trace bar gained a Simulation events list (every reasoner check, active highlighted).
- **Practice a fault on this network**: preview overflow launches `DynamicBreakFixGenerator.fromPlan` for the current (layout-aware) plan into the break-fix lab.
- **Glyphs**: laptop, printer, phone, and hub/bridge kinds added to `PtGlyphPainter` + `ptGlyphKind` mapping (laptop no longer draws as a CRT PC).

Still open:
- Drag-and-drop from the palette (tap-to-place only; phone-first), PT note/rectangle tools, live-PT mirror panel, per-step build coach on canvas.
- Device panel Ask opens chat by project name (not the originating conversation key); fault practice launches English (no arabic flag in preview).
- The rest of round six's still-open list (pilot, signing material, runtime proofs, remaining l10n, Python blockers seam).

### 2026-12-12: round eight (workspace parity II + remaining surfaces)

Done (working tree):
- **Palette drag-and-drop**: device tiles drag onto the canvas (placement at the drop point, same path as tap-to-place); cable tiles dragged onto a device enter connect-from-there with that kind pending (DragTarget inside `TopologyCanvas`, coordinates converted via the view transform + frame origin).
- **Note + rectangle tools**: `_PreviewMode.note/.rect` - tap to pin a note (tap near it to remove), two-tap rectangle with label (tap inside to remove). Both painter-rendered and persisted into the plan's notes as `pt-note:`/`pt-rect:` entries, synced on every `_change`.
- **Live Packet Tracer mirror**: preview overflow opens a sheet polling `statusDetails`/`runSummary`/`shots`/`inventory` every 3s - latest run screenshot (`Image.memory` from the base64 shot), phase, current action (latest `action_results`), devices done, inventory match counts. Graceful unavailable states.
- **Guided-build coach**: workspace strip (Design chosen → Checks pass → Built .pkt → Verified live) derived from readiness, record status and build-job history, live via `ListenableBuilder`.
- **Runtime-proof preview lines**: `ProjectChecks.preview` now appends the live evidence a tester should capture (DHCP lease via offering server, OSPF adjacency, HTTP service) when the plan carries those services - describing proof, never claiming it offline.
- **l10n finished for Settings subtitles + AiPill** (subagent): 14 keys, EN byte-identical (online tooltip via a `{provider}` placeholder reproduced exactly), Arabic translations, `test/app_l10n_test.dart` extended.
- **Python blockers seam** (subagent): blockers cluster extracted into `journal_store.py` behind call-time-global wrappers (constants re-exported, cache identity preserved); `test_journal_blockers_store.py` (10 tests). Full sidecar suite 667 passed, 7 skipped; the 2 order-dependent `test_auto_learning` failures reproduce on the unmodified tree.
- **Test pins** (subagent): serial→copper cable-type change clears `dce` (saved link + build payload); exact-coordinate tier-snap golden (`test/layout_snap_golden_test.dart`, derivation from the layout algorithm cross-checked against the pinned tree reference).

Still open:
- Pilot with people + T15 runtime proofs (protocol in `docs/runtime-checks-t15.md`); release keystore provisioning.
- l10n: destination descriptions (capability-registry refactor) are the last surface.
- Python seams: LLM/CLI-compile clusters after the blockers slice.
- Device panel Ask opens chat by project name (not the originating conversation key); fault practice launches English (no arabic flag in preview); palette cable drag binds to nearest device within 48px only.

### 2026-12-12: round nine (device CLI/GUI windows, protocol state, palette v2, 1.3.0)

Done (working tree):
- **Interactive device CLI** (`device_cli_simulator.dart`, subagent + central wiring): hosts answer `ipconfig`/`ping`; routers/switches answer `show ip interface brief`, `show ip route`, `show vlan brief`, `show ospf neighbor`, `show running-config`, `show arp`, `ping` from the plan via TopologyReasoner verdicts in PT formats; `enable`/`configure terminal`/`interface`/`ip address`/`no ip address` mode ladder applies addressing edits back through the preview's `_change` flow. Dark terminal widget in the preview device panel; viewer panel gets a read-only evidence terminal (`show` from decoded config, no invented live state).
- **Protocol state** (`protocol_state.dart`, subagent + central wiring): STP roles per L2 component (BFS tree, redundant ends alternate), OSPF adjacency (same-subnet addressed router pairs; DR/BDR by highest router-id), power-off notes (`pt-power-off:` persisted with plan notes). Painter precedence: powered-off > shutdown > STP alternate (orange diamond) > OSPF down > addressing rules. Power toggle in device panel header and node menu.
- **Palette v2**: category tabs + specific-model tiles (tap arms that model, drag drops that model via `onModelDropped`), cable tiles drawn as real mini-cables (`_CableSwatchPainter` using `ptCableStyle` dash/zigzag).
- **Immersive workspace**: overflow toggle hides toolbar/warnings/edit wrap/palette/trace bar; slim Ask + Exit row floats over the canvas; Esc exits.
- **Simulation OSI layers**: events list rows prefixed with their layer (L1 Physical / L3 Network) from the check name.
- **Wireless associations**: painter draws dashed arcs from each wireless client to its nearest AP within 420 units (`ptWirelessAssociations`, tested); documented heuristic - plans carry no per-client SSID binding.
- **Release 1.3.0+7**: version bumped across pubspec, fallbacks, Windows resource, in-app changelog and CHANGELOG.md (version-contract test covers all); Android APK built as dist/NetBuilderAI-Android-1.3.0+7-release.apk (locally debug-signed - no keystore on this machine, verifier script flags it honestly; versionCode 7 installs over 1.2.2+6 builds).

Still open:
- Pilot with people + T15 runtime proofs; release keystore provisioning (four `ANDROID_*` secrets).
- l10n: destination descriptions (capability-registry refactor).
- Python seams: LLM/CLI-compile clusters.
- Device panel Ask conversation key; fault practice Arabic flag; wireless association is proximity-based until plans carry SSID bindings; CLI `conf t` editing is `ip address`-only (no VLAN/OSPF config-mode edits).

### 2026-12-12: round ten (real-device fixes: CLI completeness, conclusive ping, placed-PC ports, blank canvas)

From on-device testing screenshots of the 1.3.0 build:

Done (working tree):
- **CLI completeness** (subagent): `DeviceCliSession` gained per-word unique-prefix abbreviation (`en`, `sh ip int br`, `show run`), mode-filtered command tables generated from pattern tables (help can't drift), `hostname` rename with full reference rewriting, `show version/interfaces[/status|/trunk|switchport]/cdp neighbors/mac address-table/spanning-tree/access-lists/users`, `copy run start`, `reload`, config-mode `ip address`/`no ip address`, loopback ping, unowned-IP rules, host `tracert`, `arp -a`, `ipconfig /all|/release|/renew` with session lease state, ASA flavours, and GUI-only notes for AP/printer/phone-class devices. 72 service tests pass.
- **Conclusive offline ping** (subagent + central fixes): `PktAnalysisChat.checkPing` now proves reachable/blocked from addressing, cabling, interface state, switchport VLANs, routing (via TopologyReasoner) and ACL evidence; DHCP-with-pool and undecoded-config cases stay honestly inconclusive; blocked answers keep the cable path for trace stepping. 10 new conclusive-verdict tests + viewer suite pass.
- **Placed-PC ports bug** (subagent): root cause was `variant.modules.isEmpty` excluding PC-PT (its Ethernet port arrives on the host module), leaving a freshly placed PC with no nameable port. Editor now requires unanimous canonical name sets across matching variants, names router ports from saved config, adopts sibling layouts, falls back for single-port hosts, and placement refuses an unnameable clone loudly. Picker dedupes canonically and finds ports by abbreviation.
- **Interface rows**: editable rows rendered only detail text (invisible when empty) and port rows rendered `port: up`; both now render name + state chip + edit button only when actionable.
- **Evidence CLI**: modes (enable/config), abbreviations, `show cdp neighbors`, `show mac address-table`, `show ip route` (connected/static/OSPF-remote via link BFS), `show arp`, `show version`, `show access-lists`, `show interfaces status/trunk`; config-changing commands explain the read-only boundary. Both terminals use a fixed dark PT console (the inverseSurface box rendered near-white in dark theme).
- **Blank canvas**: hub action `plan.blankCanvas` + Library entries open `TopologyPreviewScreen(startInEditMode: true)` on `NetworkIntent(projectName: 'Untitled network')` (empty frame is guarded in the canvas; `parseSimple('')` deliberately not used - it invents a starter lab). `_savePlanEdit` lineage-guards by project name so a blank save doesn't parent to an unrelated open plan.
- **Release 1.3.1+8**: bumped across pubspec/fallbacks/Runner.rc/changelogs; APK rebuilt and badging-verified (versionCode 8, locally debug-signed - verifier flags it; installs over 1.3.0+7 and earlier builds with the same local signature).

Still open:
- Pilot with people + T15 runtime proofs; release keystore provisioning.
- l10n: destination descriptions (capability-registry refactor).
- Python seams: LLM/CLI-compile clusters.
- Device panel Ask conversation key; fault practice Arabic flag; wireless association proximity heuristic; CLI config-mode editing beyond `ip address`/`hostname` (VLAN/OSPF/interface down remain simulated-silent); placed non-host devices with unnamed catalog ports and no sibling/config proof still refuse placement loudly by design.

### 2026-12-14: device CLI breadth + workspace looks

Done (working tree):
- **Device CLI grew the CCNA configuration families.** VLAN configuration mode (`vlan 10` -> `SW1(config-vlan)#`, `name SALES`, `no vlan 10` deleting the name with it), `switchport mode access|trunk`, `switchport access vlan`, `switchport trunk native vlan`, interface `description`, `ip default-gateway`, `ip routing`, static `ip route`, `router ospf|rip|eigrp|bgp` with `network`/`router-id`/`passive-interface`, `enable secret|password`, `username ... secret`, `line con|vty` with `password`/`login`/`exec-timeout`, `banner motd`, `service password-encryption`, `write memory` and `clear counters`.
- **Session running config.** Commands the plan does not model are stored per session and printed by `show running-config` after a `!`; passwords are shown in a simulated MD5 form and never echoed. `show vlan` merges session VLANs, so a VLAN a student just made appears in the VLAN table.
- **More shows:** `show vlan` / `show vlan id <n>`, `show ip interface [name]`, `show ip dhcp binding|pool`, `show interfaces counters errors`, `show logging`, `show processes cpu`, `show memory statistics`.
- **PC command prompt:** `nslookup`, `netstat`, `telnet`, `ssh`, `ftp`, `dir` beside the existing `ipconfig`, `ping`, `tracert`, `arp -a`. Telnet/SSH/FTP use the reasoner, so a cabling or addressing fault times out instead of pretending to connect.
- **Canvas looks:** device glyph bodies use a top-lit gradient and a contact shadow, each device sits on a soft white card, and cables get a faint shadow plus a connector plug at each end. Cable colours, dash patterns, widths and elbow geometry are unchanged (their pins still pass).
- **Tests/pins:** new `test/device_cli_extended_commands_test.dart`; the `show ip ?` pins gained the `dhcp` row the PT command reference has; the interface-mode next-word pin now lists the new `description`/`switchport` words; `assess` prefers a longer complete command over a shorter one with optional arguments.
- Checked: `flutter analyze` clean; 139 focused CLI/canvas tests pass; the workspace was rendered to PNG and reviewed.
- **ACL, DHCP pool, interface range (same pass):** `access-list <1-199> permit|deny ...`, named `ip access-list standard|extended <name>` with its own `(config-acl)#` mode (`permit`/`deny`/`remark`/`no`), `ip dhcp pool <name>` with its own `(dhcp-config)#` mode (`network`, `default-router`, `dns-server`, `domain-name`, `lease`, `option`), and `interface range ...` (port commands store, `ip address` is refused because the plan cannot address a range). `show access-lists` and `show ip dhcp pool` read the session lines.
- **Coverage gate:** `test/cli_coverage_gate_test.dart` reads the PT 9.0.0 reference and writes `build/cli-coverage.txt`. It measures the first keyword of every command in the 17 PT modes this simulator serves: **180/187 (96%)** now, with per-mode floors that only rise and a printed missing list per mode.
- **Stored-keyword commands (same pass):** a `_storedKeywords` table registers the remaining PT first keywords per mode as commands the CLI accepts and keeps in the session running config without modelling them (`aaa`, `ntp`, `snmp-server`, `crypto`, `class-map`/`policy-map`, `duplex`, `speed`, `mtu`, `storm-control`, `debug`, `dir`, `area`, `redistribute`, ...). `ipv6` uses two-word patterns so typing `ip` still means `ip address`; `assess` prefers exact keywords over longer words that start with them (`vpdn` vs `vpdn-group`, `ip address` vs `ipv6 address`). Only the six user-EXEC keywords (`connect`, `disconnect`, `resume`, `ssh`, `telnet`, `terminal`) and privileged `disconnect` stay out, because the bare user `?` pin and the `dis` -> `disable` pin are exact.
- **ACL block fix (same pass):** re-entering a named ACL after making another one now inserts new rules at the end of that ACL's own block instead of the end of the config, and a repeated rule is still skipped. `_aclRuleExists` scans only the contiguous rule lines after the header. New test: `re-entering an ACL puts new rules inside its own block`.

Still open (recommended order):
1. **User-EXEC keywords:** add `connect`, `disconnect`, `resume`, `ssh`, `telnet`, `terminal` (and privileged `disconnect`) after reworking the exact bare user `?` and `dis` pins, then raise the last floors to 187/187.
2. **Release checks:** T15 runtime proofs (`docs/runtime-checks-t15.md`) and one manual phone check; then the keystore and a 1.3.3 package.
3. **Pilot with people** and mine the first real export into misparse fixtures.

### 2026-12-17: performance + declutter + understanding round (two agents, three subagents)

Done (working tree):
- **Canvas smoothness:** packet envelope split into a `repaint:`-driven overlay (`_PacketEnvelopePainter` + preview `_packetNotifier`) above a `RepaintBoundary`-cached static layer; pan/zoom no longer repaint per pixel (binary viewScale LOD at 0.55, quantized tile rects only over 150 nodes); dot grid via `drawPoints`; hoisted `[^a-z0-9]` regex + pre-indexed `_LinkStateLookup`; halo-text LRU cache; `setEquals`/`mapEquals` in `shouldRepaint`; STP/OSPF/hardware checks memoized by intent identity in preview and PKT viewer (the 50 ms trace timer now only moves the packet).
- **`.pkt` build speed/RAM:** stripped the 4.14 MB embedded JPEG (`IMG_8918.JPG`) from the Server-PT template (now 67 KB) with a harvest guard in `pkt_template_build.py` (+ pytest); `prepareSnapshot(onlyFiles:)` sends only needed templates across the isolate (was all 225 files every build); `TransferableTypedData` return path; O(1) physical-workspace leaf index.
- **Bundle size:** CI builds `--split-per-abi` APKs and verifies each signature; `useLegacyPackaging` compresses `.so`s (arm64 download ~180 MB -> ~63 MB before compression); Windows sidecar now builds in a clean venv from `sidecar/requirements.txt` with cv2/numpy/scipy/matplotlib/pandas/pytest/torch/tkinter excluded.
- **Chat streaming:** incremental `StreamReplyDecoder` (O(N) total, was O(N²) rescans) wired into the live path; preview and offline-reveal repaints throttled to ~40 ms batches. Reveal batching is by tick count, not wall-clock: a clock-based skip schedules no frame and starved `pumpAndSettle` mid-reveal (found via a load-dependent A52 failure). Offline turns parse via `parseSimpleAsync`.
- **SQLite:** `conversations()` single LEFT JOIN (was 3 correlated subqueries + up to 200 sequential title queries); `_pruneChat` throttled to every 50 inserts; single-row writes re-index one FTS doc (`upsertDoc`/`deleteDoc`) instead of wiping learned/concept FTS; fallback search uses a cached inverted index keyed on doc-list identity; sidebar search debounced 250 ms. Pinned by `test/memory_knowledge_perf_test.dart`.
- **Main-isolate spikes:** ~17 MB `tokenizer.json` now parses in `Isolate.run`; model-download progress notifies throttled (512 KB / 200 ms); hot `RegExp(...)` hoisted to `static final` across network_intent, networking_intellect, offline_guardrails, nlu/slots, packet_tracer/catalog, semantic tokenizer.
- **Screen declutter:** Builder Detail lost the always-on "No plan issues found" banner and its separate Audit panel (merged into "Run this plan"); Memory lost the standing "What it learns" banner (header + health strip carry it); Labs grading banner shrunk to one dense line. Home/Settings/Toolkit/Analyze were already sectioned/tabbed - audited, left intact.
- **Understanding (probe-driven, `test/understanding_gap_regression_test.dart`):** "10 end devices", "10 desktops" and counted generic "devices" now plan PCs (generic devices only when no endpoint kind was named - an inventory total over named kinds must not double-count; pinned by the 48-device regression); "5 x pc" multiplier cross counted; a globally placed "router at top" is no longer multiplied per floor. New topics: OSI model in plain words, printer-wifi (security/address/range, bypasses the generic connectivity flow and stack ladder), whole-house wifi placement, and "quiz me on X" (one question + revealed answer + pointer to the scored practice exam; stateless by design). All three pinned in the topic routing matrix; golden benchmark stays 200/200.
- **Arabizi (Franco-Arabic) bridge:** new `lib/services/arabizi_bridge.dart` - strict detection (digit-letter token with a vowel and a non-final digit, or two dictionary markers; `gns3`/`iperf3`/`SNMPv3`/`b2b` stay English), token transliteration to Arabic script with networking loanwords kept in Latin, then the existing Arabic bridge does canonicalization. Wired into `TextNormalizationPipeline` and the offline assistant. Two false positives were caught by existing suites (gns3 identity regression, SNMP/iperf3 golden misses) and pinned in the new test.

Still open:
- Full `ValueNotifier`-scoped streaming bubble (key-identity refactor) - throttling captured most of the win at far lower risk.
- Canvas paint-budget and on-device-build-with-servers perf canaries (existing 300-device smoke + builder suites cover correctness; no new timing canary added this round).
- Release keystore for signed split APKs (CI signing guard already verifies); Windows installer rebuild to confirm the lean sidecar bundle size on a clean machine.
- T15 runtime proofs and the people pilot (unchanged).

### 2026-12-17: protocol reasoning, CLI persistence, drift, teaching trace, learning pass

Done (working tree):
- **Protocol-aware reasoning:** STP-aware path walk, typed static/OSPF routing in both directions, VLAN/trunk checks, first-match ACL verdicts with implicit deny and cannot-tell for undefined ACLs, HSRP virtual-IP gateway, NAT note; legacy plans unchanged (`test/topology_reasoner_protocol_test.dart`, 13 tests).
- **Design review + fixes:** typed findings for shutdown, missing plan VLAN, trunk missing an access VLAN, native VLAN mismatch, static-route gaps, DHCP hosts without DHCP service; HSRP/NAT/ACL strengths; `DesignReviewer.applyFix` applies the mechanical repairs. Blast radius rewritten with Tarjan articulation points (`test/design_review_typed_test.dart`, 8 tests including a 1200-node chain budget).
- **CLI typed persistence:** `vlan`/`no vlan` -> `plan.vlans`; `ip route`/`no ip route` -> typed static routes; `router ...` + `network` -> typed routing instance and OSPF areas; numbered/named ACLs and rules -> typed access lists. Session output and wrong-command errors/suggestions unchanged (`test/device_cli_plan_persistence_test.dart`, 9 tests).
- **Packet teaching trace:** DHCP DORA when the plan models a DHCP client and server; ACL check annotations (matched rule / implicit deny / undefined); NAT boundary annotations when inside/outside interfaces and typed rules exist (`test/packet_simulation_teaching_test.dart`, 11 tests).
- **Config drift:** new `ConfigDriftService` compares a pasted IOS running-config with the plan and returns paste-ready fixes for hostname, interface IP/shutdown/mode/access VLAN/trunk/native/ACL/NAT, plan VLANs, static routes and routing protocols (`test/config_drift_service_test.dart`, 20 tests).
- **Learning:** practice exam `skillResults`, `weakestSkill`, `drillSkill`, bilingual `skillLabel`, and an exam-report skill breakdown with a drill button (`test/practice_exam_test.dart`, 17 tests).
- **Language:** destination descriptions localized EN/AR; action hub shows the localized description for destination actions (`test/app_l10n_test.dart`).
- **Test isolation + perf canaries:** sidecar `conftest.py` restores LLM/AUTO_LEARN/AI_SUGGEST/LLM_ASKED/LLM_PER_DEVICE/_AUTO_SUGGEST_LAST after every test (learning-loop + auto-learning 62 tests pass in both orders); `test/performance_budget_test.dart` adds review/quality and config-drift canaries.

Still open:
- **PT recorded parity (58/86, strict 56/86):** all 28 remaining mismatches were inspected; they depend on capture-session state or volatile values (MAC/DUID, counters, ages/timers, history, LSA checksums, ping/tracert ms) or on captures truncated by the terminal screen (switch `show running-config`, CDP detail). Reaching 86/86 would require either faking fixture-specific values or weakening the comparison; the gate keeps the strict comparison. If wanted next: a separate explicitly-named "volatile-scrubbed" score alongside the strict ratchet.
- Full localization of the action hub's labels/descriptions (only destination descriptions are localized today); capability search still matches English only.
- `ConfigDriftService` is a service + tests only (no chat/UI entry point yet); DHCP pool lines and interface range lines are not compared.
- Full `ValueNotifier`-scoped streaming bubble; canvas paint-budget and on-device-build-with-servers perf canaries.
- Release signing keystore, Windows installer rebuild check, T15 runtime proofs and the people pilot.

### 2026-12-18: parity review + chat config drift

Reviewed and verified this pass:
- **Full sidecar suite:** `pytest sidecar -q` -> 674 passed, 2 skipped (environment-conditional).
- **PT recorded parity re-inspected (58/86, strict 56/86):** every one of the 28 failures carries at least one unfakeable captured value - MAC/DUID/serial numbers, counters and rates, ages/timers/holdtime, console history and syslog leftovers, clock, LSA age/checksum, ping/tracert latency - or comes from a screen-truncated capture (switch `show running-config`). Some structural differences remain alongside those values (switch `show version` and `show spanning-tree` layouts, CDP header, interface ordering, PT 9 `ipconfig /all` shape, blank lines), and closing them is useful on its own, but exact matching stays blocked until a separate explicitly-named volatile-scrubbed score is added; the strict gate and baseline are unchanged.
- **Action hub localization checked:** `arabicActions`/`arabicActionDetails` cover every registry action (pinned by `test/network_coach_test.dart`) and `AppAction.matches` searches the normalized Arabic label, description and group, so the earlier open note is stale.

Done this pass (working tree):
- **ConfigDriftService reached chat:** the existing chat running-config paste review (`_reviewConfigPaste`) now also compares the paste with the standing plan when one is open, using the new `ConfigDriftReport.toMarkdown()` (summary, one bullet per difference, one fenced block of paste-ready fixes separated by `!`; unknown device is one note with no fix block). The plan is not modified. `test/config_drift_service_test.dart` gained 3 markdown tests; `test/chat_ui_test.dart` A52 group gained an end-to-end test that a pasted R1 config shows `Plan check - R1` and suggested fixes while the standing plan stays unchanged.

Still open:
- Volatile-scrubbed PT parity score (separate from the strict ratchet); structural CLI output gaps listed above.
- `ConfigDriftService` does not compare DHCP pool lines or interface range lines.
- Full `ValueNotifier`-scoped streaming bubble; canvas paint-budget and on-device-build-with-servers perf canaries.
- Release signing keystore, Windows installer rebuild check, T15 runtime proofs and the people pilot.

### 2026-12-18: PT structural output shapes

Done (working tree):
- Closed the structural PT 9 output gaps that sat alongside the volatile values in the recorded captures, with strict parity kept at 58/86 (baseline unchanged):
  - 2960 switch `show version` now uses the full 59-line C2960 layout (simulated serials/MAC/uptime).
  - Switch `show spanning-tree` uses the VLAN0001 PVST layout (Root ID / Bridge ID blocks, hello/aging timers, interface table with role, state, cost, prio.nbr and P2p), with simulated bridge MACs and real role/port derivation.
  - `show cdp neighbors` now has Packet Tracer's two `Capability Codes:` lines, column header and columns, abbreviated ports (`Fas`/`Gig`), platform names (`C2800`, `2960`), network-device-only neighbors, and rows sorted by local interface.
  - `show interfaces` sorts interfaces naturally (Fa0/0, Fa0/1, ...) and appends the router Vlan1 CPU-interface block; blocks are no longer separated by blank lines.
  - `ipconfig /all` uses Packet Tracer 9's `Connection:(default port)` + `Bluetooth Connection:` layout with 32 lines, dotted MACs, EUI-64 link-local and DUID (all simulated deterministically).
  - Windows `tracert` opens with a blank line, uses PT's `...hops: ` header, aligns `X ms` columns, and puts a blank line before `Trace complete.`.
- New `test/device_cli_pt_shape_test.dart` pins each of the six shapes. The replay diff on those captures now differs only in MAC/serial/uptime/counter/timer/latency values.

Still open:
- Volatile-scrubbed PT parity score (separate from the strict ratchet); remaining structural gaps in other captures (switch `show running-config` is screen-truncated in the fixture, CDP detail layout, switch `ipconfig /all` of other host kinds).
- Full `ValueNotifier`-scoped streaming bubble; canvas paint-budget and on-device-build-with-servers perf canaries.
- Release signing keystore, Windows installer rebuild check, T15 runtime proofs and the people pilot.

### 2026-12-18: DHCP pools and interface ranges in config drift

Done (working tree):
- `ConfigDriftService` now compares DHCP pool blocks (`ip dhcp pool`, `network`, `default-router`, `dns-server`) against the plan's pools for nodes that model the `dhcp` service; missing pools get a full paste-ready block, field mismatches get targeted fixes, and extra device pools get `no ip dhcp pool NAME`. Nodes without the `dhcp` service are still not blamed for device pools.
- `interface range ...` blocks (such as `FastEthernet0/2 - 4`, `Fa0/2 - 3, Fa0/4` and `FastEthernet0/1 - FastEthernet0/4`) are expanded into their member interfaces, so commands inside them are compared per interface and fixes name each interface.
- The plan's pool derivation moved into pure-Dart `lib/services/dhcp_pool_plan.dart`, shared by `PacketTracerAdapter.serverServices` and the drift check so both agree; adapter output is unchanged.
- `test/config_drift_service_test.dart` gained 8 focused tests (5 DHCP pools, 3 interface ranges); `flutter analyze --no-fatal-infos` is clean and 177 focused tests passed (`config_drift_service`, `chat_ui`, `aaa_firewall_services`, `named_inventory_regression`, `offline_planner`, `serial_service_lab`, `pkt_service_fidelity`, `version_contract`).

Still open:
- Volatile-scrubbed PT parity score (separate from the strict ratchet); remaining structural gaps in the captures listed above.
- Full `ValueNotifier`-scoped streaming bubble; canvas paint-budget and on-device-build-with-servers perf canaries.
- Release signing keystore, Windows installer rebuild check, T15 runtime proofs and the people pilot.
