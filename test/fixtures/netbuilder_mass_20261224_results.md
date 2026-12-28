# NetBuilder offline novice challenge: 1,048 distinct prompts

Windows local benchmark, 2026-12-24. Baseline and replay use exactly the same input text and unchanged evidence checks. The 2,096 calls are 1,048 unique inputs, not 2,096 different cases. No accounts, cloud requests or real user data.

## What was checked

262 independent case/constraint combinations across 33 families: 13 arithmetic/design families with 14 numeric layouts each; 20 everyday network situations with four different help requests (first check, no spending, before buying, avoid disruption). Each has English and colloquial Arabic clean/typo pairs; typos include omissions, transpositions, merged/split words, Arabic spelling/keyboard variation, and some Arabic-Indic numerals. No user conversations or follow-up state were reused.

The actual OfflineAssistantService.reply entry point was called with raw input and the app normalizer, Packet Tracer target, and no current plan. The runtime test asserts input uniqueness, case count, no exceptions and no returned plan repair. It separately scores independent expected amounts and the presence of required decision/concept words. A running or nonempty reply is not automatically a good answer. The regex can miss helpful phrasing or count coincidental numbers: these are **evidence-screen matches**, not human correctness rates. There is no Android UI, online AI, modeled file or actual Packet Tracer execution in this benchmark.

## Results

| Slice | Baseline | Replay | Cases |
|---|---:|---:|---:|
| en-clean | 11 | 25 | 262 |
| en-typo | 12 | 12 | 262 |
| ar-clean | 4 | 4 | 262 |
| ar-typo | 2 | 2 | 262 |
| Total | 29 | 43 | 1048 |

| Family | Baseline | Replay | Cases |
|---|---:|---:|---:|
| device-power | 0 | 14 | 56 |
| address-range | 2 | 2 | 56 |
| switch-ports | 0 | 0 | 56 |
| power-left | 0 | 0 | 56 |
| shared-shifts | 0 | 0 | 56 |
| subnet-size | 0 | 0 | 56 |
| wireless-vs-wired | 0 | 0 | 56 |
| address-reservations | 0 | 0 | 56 |
| desks-per-room | 0 | 0 | 56 |
| camera-bandwidth | 0 | 0 | 56 |
| link-transfer | 0 | 0 | 56 |
| port-shortfall | 0 | 0 | 56 |
| growth-budget | 0 | 0 | 56 |
| printer-all | 0 | 0 | 16 |
| printer-wired | 1 | 1 | 16 |
| slow-corner | 0 | 0 | 16 |
| internet-vs-lan | 4 | 4 | 16 |
| one-device | 4 | 4 | 16 |
| cafe-guests | 4 | 4 | 16 |
| dual-internet | 0 | 0 | 16 |
| power-camera | 6 | 6 | 16 |
| video-call | 0 | 0 | 16 |
| switch-physical | 0 | 0 | 16 |
| moving-office | 0 | 0 | 16 |
| company-start | 0 | 0 | 16 |
| remote-shop | 0 | 0 | 16 |
| printer-moved | 0 | 0 | 16 |
| floor-no-wire | 0 | 0 | 16 |
| phones-only | 0 | 0 | 16 |
| no-internet-new | 0 | 0 | 16 |
| dns-label | 8 | 8 | 16 |
| new-studio | 0 | 0 | 16 |
| one-room-box | 0 | 0 | 16 |

## Manual check: 12 cases chosen before review

The original run returned two useful answers missed by the content screen: comparing wired and wireless when Wi-Fi and printing both drop, and preserving guest-network printer isolation. The latter could better explain why printing is unavailable. Four quantitative cases lacked their requested answer: 40 W versus 31 W, 20 DHCP addresses inclusive, 16 sockets for wired devices, and 300 MB over the idealized link. Three gave generic or incomplete guidance on a lost Internet line, a shared powered device for two lines, and serving more rooms. Three were irrelevant: Arabic Wi-Fi penetration behind two walls, a three-room startup shopping list, and a studio asking about local file transfers. This small preselected review is not a general accuracy estimate.

| Manually inspected case | Baseline screen | Replay screen | Reply text changed |
|---|---|---|---|
| device-power-0-en-clean | False | True | True |
| address-range-1-ar-typo | False | False | False |
| wireless-vs-wired-4-en-typo | False | False | False |
| link-transfer-7-ar-clean | False | False | False |
| printer-all-0-en-clean | False | False | False |
| company-start-2-ar-typo | False | False | False |
| printer-wired-3-en-typo | False | False | False |
| slow-corner-1-ar-clean | False | False | False |
| internet-vs-lan-0-ar-typo | False | False | False |
| dual-internet-1-en-clean | False | False | False |
| new-studio-2-ar-clean | False | False | False |
| one-room-box-3-en-typo | False | False | False |

## Repeatability

Fixture: test/fixtures/netbuilder_mass_20261224.json. Runner: test/netbuilder_mass_20261224_test.dart. From project root run: flutter test --no-pub --concurrency=1 --reporter expanded test/netbuilder_mass_20261224_test.dart. Synthetic per-case diagnostics and aggregate JSON are under .dart_tool/netbuilder_mass_20261224 (baseline copy: sibling _baseline). A replay overwrites current diagnostics but not the preserved baseline.

Spot check of a baseline screen match also found a false positive: the inclusive address range .36 to .62 has 27 leases, but the app discussed the enclosing /27 prefix. The numeral matched by coincidence. In the replay, the English sample about 2 cameras at 8 W plus 2 APs at 12 W correctly computed 40 W against a 31 W budget; misspelling switch as swtich still selected a different response. The Arabic power variant with the colloquial per-unit wording instead of the other phrasing still returned generic watt-class advice.

Prioritize held-out phrasing and human review, not tailoring responses just to match these patterns. Use separate planner/export and real simulator checks to test executable artifacts.

## Third replay: startup advice and typo fixes

Unchanged 1,048 unique prompts; three runs total 3,144 calls, not different inputs.

| Slice | Baseline | Power-budget patch | Latest |
|---|---:|---:|---:|
| en-clean | 11 | 25 | 25 |
| en-typo | 12 | 12 | 19 |
| ar-clean | 4 | 4 | 5 |
| ar-typo | 2 | 2 | 3 |
| Total | 29 | 43 | 52 |

| Changed family | Baseline | Power-budget patch | Latest |
|---|---:|---:|---:|
| device-power | 0 | 14 | 21 |
| company-start | 0 | 0 | 2 |

The content screen remains a diagnostic proxy; not a human accuracy or release-readiness score.

All 1,048 replies were nonempty, with zero exceptions and no plan repairs. Nine screen gains, no losses versus the prior run. Manual check confirmed that swtich now gets 40 W against 31 W, that Arabic clean correctly gets the same result despite a screen miss, and that the Arabic three-room startup now receives practical device guidance and follow-up for both spellings.

Snapshots: _baseline is the original, _poe the intermediate, and the unsuffixed diagnostics the third run.

## Fourth replay: inclusive IPv4 address range

The same 1,048 distinct inputs were replayed, 4,192 calls over four runs. All calls returned replies without exceptions or unintended plan repairs.

| Slice | Baseline | Power-budget patch | Startup/typo patch | Address range patch |
|---|---:|---:|---:|---:|
| en-clean | 11 | 25 | 25 | 38 |
| en-typo | 12 | 12 | 19 | 30 |
| ar-clean | 4 | 4 | 5 | 19 |
| ar-typo | 2 | 2 | 3 | 10 |
| Total | 29 | 43 | 52 | 97 |

| Changed family | Baseline | Power-budget patch | Startup/typo patch | Address range patch |
|---|---:|---:|---:|---:|
| device-power | 0 | 14 | 21 | 21 |
| address-range | 2 | 2 | 2 | 47 |
| company-start | 0 | 0 | 2 | 2 |

All 45 new screen matches came from address ranges, with no lost matches. A stricter check for the exact count stated as the actual answer found 0 -> 0 -> 0 -> 46 of 56: latest EN clean 14/14, EN typo 11/14, Arabic clean 14/14, Arabic typo 7/14. The two prior screen hits were incidental /27s, not 27 leases. One was corrected and the English prompt misspelling both adresses and phons is still a false positive. Ten range prompts still need work, all typo variants. The .33 through .52 example now gives 20 leases in all four slices, distinguishes pool count from Wi-Fi capacity, and notes reservations and subnet validity.

The screen is not a release or accuracy score. Intermediate diagnostics are preserved under _baseline, _poe and _startup.

## Fifth replay: shared Internet outage while local printing works

The identical 1,048 inputs completed again with 1,048 nonempty replies, zero exceptions and zero plan repairs: 5,240 calls across five snapshots. The unchanged screen remains 97 overall (EN clean 38, EN typo 30, Arabic clean 19, Arabic typo 10). The fourth snapshot is preserved under _range.

Exactly two replies changed, both internet-vs-lan-0 Arabic clean/typo. Both now notice that local printing still works and browsers fail even over cable; they recommend checking the ISP box light, contacting the ISP first if red or dark, and avoiding resets or assuming the ISP is at fault. Both still miss the frozen keyword screen; manual comparison confirms they are practical improvements. All other reply text and all screen decisions are unchanged.

## Sixth replay: room coverage and range misspellings

All 1,048 replies were nonempty with no exceptions or returned plan repairs. There have been 6,288 offline calls over six runs of the same 1,048 distinct prompts. The unchanged screen moved 97 to 134 (EN clean 46, EN typo 36, Arabic clean 27, Arabic typo 25). Across all six runs: 29, 43, 52, 97, 97, 134. These are not app-wide accuracy or readiness scores.

38 replies changed: 14 slow-corner, 14 one-room-box and 10 address-range. There were 37 new rubric matches and zero losses. The extra improvement corrected the earlier false positive: it now states 27 leases rather than an enclosing /27. Strict extraction of the explicit count now matches the independent oracle in all 56 address-range prompts, 14 per language/spelling slice, up from 46.

The two room families each rose from 0/16 to 14/16 on the frozen screen. The Syrian Arabic back-room sample now suggests using the same phone/Wi-Fi/site near and far from the router and checking for a cable socket before buying, without interrupting work. Four remaining room cases are English typos involving wroks, whta, compny or frist; the app still responds with generic gateway or simulator advice. The fifth snapshot is preserved under _outage.

## Blinded benchmark calibration

A deterministic stratified selection took 24 baseline/final pairs, six per language/spelling slice (one persistent screen hit, two screen gains, three persistent misses, with distinct families within each slice). A/B order was randomized and version and rubric were hidden during grading. A satisfactory reply directly answered the task and gave the requested practical decision/check or an exact calculation with a relevant qualification. A technically related checklist that ignored the stated observation or beginner constraints did not count. Both versions were assessed before revealing the rubric. This purposive sample is not an estimate of app-wide accuracy.

| Run | Human satisfactory | Screen true positive | Screen false positive | Screen false negative | Screen true negative |
|---|---:|---:|---:|---:|---:|
| Baseline | 1/24 | 1 | 3 | 0 | 20 |
| Final | 10/24 | 9 | 3 | 1 | 11 |

Nine sampled prompts improved, none regressed and 15 were unchanged. The correct Arabic calculation of 164 W against a 155 W budget was missed by the screen. Generic network diagnostics did not give the beginner a direct, plain-language DNS check in two versions of the IP-works/name-fails prompt; abstract guest isolation did not say what to try with the cafe's existing equipment. These three persistent false positives demonstrate why the unchanged screen is a monitoring tool, not release evidence.


## Conservative evidence evaluator baseline

Run: `python test/fixtures/netbuilder_mass_20261224_semantic.py --compare .dart_tool/netbuilder_mass_20261224_baseline/synthetic_replies.jsonl`. This optional standard-library postprocessor is independent of the Dart harness; it compares all frozen prompt IDs, text and expected numbers and retains the historical screen. It verifies explicit inclusive lease-count clauses and overload calculations with a shown equation and capacity conclusion. Empty, off-topic, exception, mutation and absent required amount are failures; unverified content is manual-required, including every scenario for which the current evaluator cannot establish intent. Matching a number by itself never verifies a reply.

Sixth snapshot: 77 verified (56 address ranges and 21 overload answers), 611 definite failures and 360 manual-required, versus 134 historic screen hits; these conservative categories are not estimates of general accuracy. Highest-volume first work: five switch-port sizing families (280 definite failures), then remaining power, uplink speed, ranges with exclusions and growth arithmetic. CIDR needs an explicit-prefix and sufficient-capacity rule, and advice must respect each scenario's constraints instead of matching jargon. Ten independent evaluator assertions include incidental prefix/port numbers, wrong math, Arabic digit normalization and unintended plan mutation.


## Seventh replay: physical switch ledger and printer triage

Run 89568: exactly the same 1,048 prompt IDs, raw text and expectations; 1,048 nonempty replies, zero exceptions or plan repairs. Legacy evidence score 134 to 289 (EN clean 86, EN typo 75, Arabic clean 65, Arabic typo 63). Under the same expanded strict evaluator the preserved sixth replay is 77 verified / 611 hard failures / 360 manual-required, and this seventh replay is 235 / 491 / 322. The seventh snapshot is archived under _port_printer. Results are offline service checks only, not UI acceptance, app-wide accuracy or release readiness.

- Unequal switch pair and shortfall: each 56/56 independently verified by direct reported outcome and supporting ledger arithmetic. One 5 + 16-port example explicitly subtracts two inter-switch sockets and one router socket to reach 18. Another subtracts two already-free sockets from seven wired additions to reach five, without subtracting the uplink twice.
- Printer smoke in the frozen run: combined legacy screen 44/48; expanded strict rules established 46/48. Both strict exceptions were Arabic installer answers about failed printing during a Wi-Fi interruption. Manual review confirmed safe, specific advice: ask whether a wired computer can open a website and print a test page during the drop. Also manually checked the Arabic changed-address cases: compare the actual display to the configured address and ask about a reservation only if they differ, without resetting or guessing an address. Those last two are strict-verified despite legacy misses. Manual observations are separate from the automated totals.
- 35 PoE reply strings also changed, with no strict classification or historical screen change in that family. The sixth snapshot remains archived under _rooms.


## Eighth replay: endpoint counting and shared connection triage

Run 43079 compared the archived _port_printer output with this run using identical prompt IDs, text and amounts plus the same expanded evaluator on both snapshots. All 1,048 replies were nonempty with zero errors/plan repairs. Eight runs total 8,384 calls over the original 1,048 distinct prompts. The legacy screen rose from 289 to 481 (EN clean 132, EN typo 121, Arabic clean 115, Arabic typo 113). Strict evidence: 235/491/322 -> 435 verified / 320 hard failures / 293 manual-required. The eighth snapshot is archived under _endpoint_connection.

Exactly 200 replies changed and all 200 now meet the strict checks. Each of three arithmetic families improved to 56/56: shared desks across shifts, wired sockets for wired versus Wi-Fi-only devices, and desk cables/tills by room. Both connection families reached 16/16 against task-specific strict checks. The old screen caught only eight of the 16 improved upload/video replies. No other reply changed.

Independent examples: 11 shared computers + 2 printers = 13 ports, ignoring headcount and uplinks; 12 PCs + 5 wired access points = 17 sockets if the boxes use Ethernet, not if plugged in for power only; six rooms with five desks each plus two tills = 32 before the uplink. The Syrian Arabic upload example compares an ongoing upload and its natural completion without interrupting checkout or blaming the provider. The two-line example explains how a shared powered device can break both paths without implying both lines failed, and inspects lights instead of unplugging. No physical network test or release readiness is implied.


## Ninth replay: rate, transfer size, growth, DNS and local storage

Canonical session 64340: all 1,048 distinct inputs replied, zero exceptions or plan repairs. Nine runs total 9,432 calls over the same cohort. Compared against _endpoint_connection and enforced identical IDs, inputs and expected values. Archived as _rate_dns_studio. Legacy score 481 to 671 (EN clean 177, EN typo 166, Arabic clean 165, Arabic typo 163). The expanded strict evaluator applied equally to both snapshots: 435 verified / 320 hard failures / 293 manual-required to 625 / 141 / 282. No prior verified answer or legacy screen match was lost.

Strict gains were 56 camera bitrate, 56 transfer size, 56 ceiling-rounded growth, 8 DNS and 14 local studio storage. The reply types respectively require camera count times Mbps, rate times time divided by eight for decimal MB, and ceiling after applying percentage growth with uplinks counted separately. Manual spot checks confirm the English DNS answer tests the exact hostname with its existing resolver and records address or error without changing settings. Its equivalent Syrian Arabic answer is sensible but currently manual-required due to wording. The studio replies first distinguish local storage from cloud sync, then use a small wired/Wi-Fi comparison only if safe; they do not promise an ISP upgrade would fix a local copy.

Remaining arithmetic priorities: spare power 56 hard failures, address reservations 56 hard failures, subnet size 56 ungraded, remaining power overload 21 hard failures and 14 ungraded. Candidate advice-validation clusters: remaining DNS replies (8 ungraded), outage/one-device checks, and the two room-coverage families. Offline only; unknown is not a pass.


### Scoring-only supplement: grounded room coverage and DNS

No runtime changes or replay. The archived eighth and ninth runs were rescored under one rule revision. Rooms require the same client and Wi-Fi near/far comparison, a coverage conclusion conditional on the actual contrast, no forced setting changes or interruptions, and a concrete cable/outlet question when the prompt asks what to ask an installer. DNS requires the exact hostname on an affected device using its configured resolver, recording the address/error with no changes, plus the installer question when requested. Clear simulator-topology or generic gateway guidance for a room contrast is a definite miss. Equivalent English and Syrian phrases were checked independently. Other old labels were unchanged.

Under these rules, eighth = 463 verified / 324 hard failure / 261 manual-required; ninth = 661 / 145 / 242. The prior scorer's ninth result 625 / 141 / 282 stays recorded above; this is a scoring-only refinement, not a runtime gain. Of the 282 previously ungraded ninth replies, 28 room responses and 8 DNS responses are now verified, 4 English typo room replies definitely miss the requested task, and 242 remain uncertain. Both room families are 14/16, DNS 16/16. Legacy screen stays 481 and 671 for the respective archives.


## Tenth replay: remaining watts, reserved pool, endpoint and gateway triage

Canonical session 85790: 1,048 nonempty replies; zero errors, exceptions or unintended plan repairs. Ten runs total 10,480 calls over the same 1,048 distinct prompts. Compared against _rate_dns_studio under the same strict evaluator on both archived and new outputs, checking IDs, raw text, and expected values. Legacy screen 671 to 811 (EN clean 210, EN typo 203, Arabic clean 200, Arabic typo 198). Strict evidence 661 verified / 145 hard failures / 242 manual-required to 809 / 28 / 211.

Exactly 148 replies changed, all newly verified with no losses: spare watts 56, disjoint reserved-pool 56, isolated laptop 16, second-router gateway 16, room coverage 4. Examples: 120 minus 6 equals 114 W with per-port limits separate. A pool of 36 usable minus three reserved leaves 33 without assigning any addresses. The laptop advice first checks that the working phone is actually on Wi-Fi instead of cellular, compares the exact network and website, and does not alter settings. The gateway advice compares only devices intended to share one network, without unplugging anything or assuming that a different gateway proves the cause. The four earlier English room typo misses now give the same safe near/far test as the other variants. Some good replies remain ungraded; ungraded is not passed. The latest snapshot is archived as _power_pool_endpoint.


### Tenth replay scoring supplement: sufficient PoE, exact hard failures, and CIDR

The original 28 hard failures before this scorer revision were device-power-{0..13}-ar-typo (14), device-power-{1,3,5,7,9,11,13}-en-typo (7), power-camera-{1,2,3}-ar-typo (3), and company-start-{0,1}-en-{clean,typo} (4). The English numeric parser loses paired swtich/camras spellings; the Syrian parser loses السوتش or وحده/وات; symptom/startup wording sometimes falls outside the network-topic gate entirely. Findings were handed to the corresponding runtime workers. All but PoE/CIDR were already verified among quantitative families.

This was an archive-only rescoring, not a new runtime test: seven underlying PoE questions actually have sufficient total watts. Their 14 clean replies show the correct load and remaining headroom, qualify the decision as total watts only, and require per-port checks. The validator now accepts sufficient and overloaded cases based on the actual calculation, not the word exceeds. Separately, the CIDR criterion computes the least address block from the frozen host count (router counted already), and expects the direct prefix, usable capacity and next smaller block's lower capacity. All 56 old generic replies lack even the requested prefix and are now confirmed failures, not regressions. Equal regrade: ninth 675 verified / 201 hard failures / 172 manual-required; tenth 823 / 84 / 141. Legacy scores 671 and 811 unchanged. Official prior scoring remains above.

Unresolved advisory clusters on the tenth archive: 16 each local-vs-ISP outage, guest isolation, physical switch cabling, moving office, remote shop continuity, upstairs without cable, and phones-only; 13 powered-camera symptom replies; 12 startup replies; and two each in printer-all and local studio. These are not passes until grounded checks or manual assessment support them.


## Eleventh replay: smallest IPv4 subnet, PoE typos and site advice

Canonical session 76332 completed the same 1,048 unique prompts with 1,048 nonempty replies, zero errors or plan repairs. Eleven runs, 11,528 requests over the frozen cohort. Compared _power_pool_endpoint and this run with identical enhanced scoring and immutable inputs/expected values. Old screen: 811 to 920 (EN clean 238, EN typo 238, Arabic clean 223, Arabic typo 221). Strict: 829 verified / 84 hard failures / 135 manual-required to 976 / 3 / 69. Tenth was previously 823 under the older criteria; six unchanged startup replies qualify under the new existing-equipment checks. No loss of a verified reply. New archive: _cidr_poe_site_advice.

177 replies changed: 56 subnet, 49 PoE (21 new verifications), 16 each cafe, move, no-drill and phone-only, and eight startup. Total added verifications: 147. Each IPv4 subnet reply gave required capacity and the insufficient next-smaller block (18 usable requires /27 with 30 usable, /28 has 14). All 56 PoE replies passed the total and appropriate budget conclusion, including sufficient vs overloaded. Manual checks: check existing private-LAN isolation rather than trusting a guest network name; trace a working jack to the downstairs router before moving tills; compare the same phone/call near and upstairs without drilling; count only actual Ethernet links for Wi-Fi phones; check existing provider gear before buying for a three-room startup. Four startup replies still do not explicitly answer what to ask the installer.

Remaining: three definite Arabic camera-power symptom misses; 69 manual-required (16 each Internet-vs-LAN, parallel Ethernet, remote shops; 13 camera-power symptoms, four startup installer, two each printer-all and studio). This is only offline service acceptance. Unknown replies do not pass.


## Twelfth replay: outage, parallel cabling, camera power and offline sales

Canonical session 54249: all 1,048 unique inputs returned replies, no errors or unwanted plan repairs. Twelve runs = 12,576 calls over the unchanged 1,048 prompts. Full comparison with _cidr_poe_site_advice using exact ID/input/expectation matching. Archived as _outage_loop_camera_remote. Legacy screen 920 to 956 (EN clean 245, EN typo 245, Arabic clean 233, Arabic typo 233). Symmetric extended strict scorer: 980 verified /3 failures /65 ungraded before, 1,036 verified /8 failures /4 ungraded after. The prior 976 readout is unchanged in the previous report; two existing Arabic printer replies and two studio replies were confirmed only after recognizing equivalent dialect phrasing, with no runtime edits to those replies.

Exactly 72 changed texts. Confirmed 16 new responses in each of four families: Internet-vs-LAN now contrasts local printing and wired browser failure, checks provider status light and avoids resetting or assigning fault without evidence; parallel-cable responses trace both connected paths and document port ends without disconnecting; powered-camera replies check affected PoE port, required class/power and switch-wide budget before disturbing working devices; remote-shop answers distinguish offline POS capability and later stock sync without assuming support or interrupting tills. Installer variants require an explicit grounded question, not just keywords.

Eight confirmed regressions, all moving-office-{0,1,2,3}-en-{clean,typo}: the single-office relocation with a downstairs router now receives unrelated two-shop POS offline-sync advice. All had previously verified. Four remaining ungraded are company-start-2-{en,ar}-{clean,typo}, which lack the specific question to ask the installer. This is not a 1,048/1,048 pass. No build, push or deployment.


## Thirteenth replay: all frozen offline acceptance checks verified

Canonical session 47362 completed with exit 0, 1,048 nonempty replies, no exceptions and no unintended plan repairs. Thirteen completed full runs = 13,624 calls over the same 1,048 distinct inputs, not 13,624 different prompts. Final archive: _verified_offline_1048. Compared directly with _outage_loop_camera_remote. Every prompt ID, raw prompt, expected amount, variant and total stayed frozen. Both snapshots used the final strict evaluator. Exactly 12 reply texts changed, none of the previously verified replies changed: eight moving-office regressions recovered, and four startup installer questions now qualify. Strict: 1,036 verified / 8 definite failures / 4 ungraded -> 1,048 verified / 0 definite failures / 0 ungraded. There are 262 verified in each of English clean/typo and Syrian Arabic clean/typo.

Independent review of all twelve changed replies: office replies again check the jack feeding the downstairs router, compare same-phone Wi-Fi coverage before spending, answer the requested installer question, and explicitly avoid disconnecting working devices when asked. Each startup installer variant provides one concrete question: which work rooms can get online now using the existing Wi-Fi or a working network socket? They no longer respond with general intake questions. Previous protected advice, arithmetic and scenario checks were unchanged.

The unmodified legacy keyword screen remains 962/1,048 (956 prior). It gained the eight repaired English movers and lost two Arabic startup matches because its phrasing screen was written for broad startup advice, not one grounded installer question. The strict result is a benchmark fixture milestone only. This run exercised the actual offline assistant service, not live Android/desktop interaction, Packet Tracer execution, online model accuracy, or arbitrary future prompts.
