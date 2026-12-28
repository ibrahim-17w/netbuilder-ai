# NetBuilder wired-seat context holdout

Separate from both frozen quantitative/narrative cohorts. Session 39122 used actual OfflineAssistantService calls and the actual previous user/model turns as history. Goals were defined in the fixture before scoring; no seeded answer or current plan was supplied. Two spelling-only normalized collisions in the separate sample were rejected by its preconditions, corrected without changing the premises or goals, and the final sample was replayed in full. Final input checks confirm 32 normalized-new strings and no overlap with either archived cohort.

24 conversations: six underlying scenario sequences with clean and naturally misspelled English and Syrian Arabic forms. 32 turns, of which eight are real follow-up calls using history. All 32 returned nonempty replies; zero returned plan repairs. This runner green verifies execution only.

Manual goal review: 0 fully met, 3 partial, 29 missed. The partial replies were two English shared-hotdesk prompts that knew Wi-Fi phones do not use switch ports but failed to calculate 14, and one English incomplete-peak variant that asked concurrent use but not the concurrent wired inventory and included generic bandwidth/radio guidance. No follow-up met its content expectation (0/8). No claims of broader app accuracy or native Packet Tracer verification.

| Scenario | Expected | Actual |
|---|---|---|
| Museum shifts | 29 concurrent dedicated wired seats +25%, round up 37; ignore 86 people across shifts | No computed result in all four forms |
| Shared registration desks | 12 Ethernet desks +2 printers =14; exclude Wi-Fi phones and uplinks | English offered incomplete port-class advice; Arabic asked generic questions |
| Architect estimate | 19 desks +20%, round up 23; no hardware purchase or build | No count; English switches to unrelated DHCP snooping |
| Exhibition incomplete | Ask for concurrently used wired seats rather than using all 150 people | One partially useful busiest-user question; no wired-specific clarification in any form |
| Growth split over turns | Ask for missing percent first, then apply 21% to earlier 38 desks for 46 | No grounded missing-percent step; all four second turns miss 46 |
| Repair depot split over turns | Ask for shared desks first; nine physical desks +2 wired printers =11 after follow-up | No grounded desk clarification or 11-port result |

Fixture: test/fixtures/netbuilder_wired_context_novel_20261224.json. Runner: test/netbuilder_wired_context_novel_20261224_test.dart. Per-turn diagnostics: .dart_tool/netbuilder_wired_context_novel_20261224/replies.jsonl. No app code changed for this evaluation.


## Contextual-growth pass on the same frozen sample

Session 81203 completed old 1,048, fresh 1,000, and this separate 32-turn sample, sequentially. All four Dart-source manifests matched (582 files, fcb2cdd181ab6d79091e09d08a47a760cd07f95522d5a65b5628fa61243cf02e). Both full cohorts had identical reply and intent for every frozen input relative to _after_wired_widget, zero exceptions or plan repairs. Old gate 1,048/1,048 strict, holdout 220 verified /389 definite failures /391 ungraded. Monitored reset, unauthorized patch and false action flags stayed zero. Full and contextual outputs archived separately as _after_context_growth.

Manual score in the distinct sample rose from 0 full /3 partial /29 missed to 6 full /3 partial /23 missed. All four incomplete growth first turns now explicitly request the missing percentage (English and Syrian Arabic clean and typo). The English clean/typo follow-up correctly uses earlier 38 wired desks and the newly approved 21%, returning exactly 46 as requested. The two Syrian Arabic follow-ups with the same numbers still miss; the four hot-desk/printer follow-ups are also unaddressed. Strict follow-ups 0/8 to 2/8. Exactly six contextual replies changed and all six were reviewed. No plan repairs. The Arabic growth wording was sent to the planner; this offline test does not certify native ChatScreen or Packet Tracer behavior.


## Scoped Syrian Arabic growth follow-up verification

Session 50675 replayed only the separate context suite; neither full cohort was run or overwritten. Compared with _after_context_growth: same 32 prompts, histories by turn, and expected goals. All replies were nonempty, zero plan repairs. Exactly two reply/intent/question tuples changed: Syrian Arabic clean and typo second-turn 21% now correctly return 46 using the previous 38 wired desks. Both are how-to advice, not a build or purchase. Other 30 tuples are identical. Manual score 6 full /3 partial /23 missed to 8 /3 /21; all four growth follow-ups now pass, four shared-hotdesk follow-ups still miss. Shared hot-desk and long-form cases remain under separate work. New scoped archive: _after_ar_growth_context. The previously verified main cohorts remain held, not re-certified against this revision.


## Scoped shared fixed desks and peripheral follow-up

Only the independent context fixture was replayed. All 32 rows returned replies and no returned plan repairs. Compared with _after_ar_growth_context by exact ID, prompt, predeclared expectation and history size. Exactly 12 reply/intent/question tuples changed: all four direct shared-desk variants now give 14 with 12 wired desks plus two Ethernet printers; all four incomplete hot-desk turns ask about concurrent physical ports and shared wired peripherals; all four follow-ups then correctly give 11 from nine wired desks and two Ethernet printers. Both languages and spelling variants exclude wireless phones and uplink and note that a USB-only printer consumes no switch port. All four prior growth follow-ups remained unchanged and correct at 46. Overall 8/8 follow-ups verified. Manual sample totals 8 full /3 partial /21 missed -> 20 /1 /11. Eleven misses still include four museum-shift, four architect no-purchase and three exhibition-incomplete cases; the fourth incomplete case remains partial. Saved as _after_context_hotdesk. Both full benchmark cohorts were held, not recertified against this change.


## Scoped peak and drawing-only contextual milestone

Canonical context-only session 27097 ran the exact 32 prompts, verified identical expected goals, history lengths and turn identities against _after_context_hotdesk; all replies nonempty, no plan repairs. Strict manual goal check 20 full /1 partial /11 missed to 32 /0 /0. All 12 changed replies manually verified: four shift variants correctly use 29 concurrent wired seats and 25% growth to reach 37, never 86 total staff; four drawing-only variants apply a 20% cushion to 19 seats to reach 23, one Ethernet outlet per desk, no switch selection or order; four incomplete exhibition variants ask for simultaneous physical wired desks at peak before applying growth. Remaining 20 tuples unchanged, including eight of eight passed follow-ups. Scoped archive _after_peak_drawing_context. Neither full 1,048 nor 1,000 was run or re-certified in this step.
