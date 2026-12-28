# Offline networking knowledge growth

The reference corpus is intentionally networking-only, keyless, and read-only.
It neither applies a topology nor sends commands or data to a network.
Keep plans, technician workflows, and precise calculators on their existing paths.

## Baseline and acceptance

Before the study expansion, the ranked index contained 545 curated records:
221 topics, 172 diagnostic playbooks, and 152 facts. The conservative
record-count target is 1,635 (1,090 additions). A broader topic and a distinct
specific symptom are different records, not necessarily two wholly unrelated
protocols. The audit reports literal shared IDs; editorial review must also
catch near duplicates across chapters. Do not count aliases, translations,
dynamic notes, copied external prose, or parameter variants as new answers.

Each record needs an original concise EN/AR answer, bilingual title and
specific aliases, a primary reference label, and one distinct question intent.
Add practical limits, expected evidence or tradeoffs when the question warrants
it. Do not embed live operations or product/version claims without a source.
Author grouped topics not generic padding; do not make up an answer to a query
that the corpus cannot support. Cancellation, offline behavior and plan actions
are unchanged. Keep examples simulated and defense-oriented.

Run the structural baseline audit with `python tool/audit_offline_knowledge.py`.
Validate the composed catalog with `test/network_study_test.dart` and test
retrieval through the actual assistant with `test/network_study_chat_test.dart`.
Also run reportable old-plan, Arabic/offtopic and exact calculation regressions.
Count the release only after the author modules are imported and verified.
## Verified coverage

The integrated catalog adds 1,139 authored entries across 24 study chapters.
Including the original 545 ranked records, the combined total is 1,684
(3.09x the baseline). English and Arabic answers count as one entry.
The native Flutter run passed 37 tests: every addition was reachable through
the offline assistant in both languages, and the existing fallback, chat
continuity, Arabic build intent, and core networking tests still passed.

## Specialized question follow-through

December 22 expanded the verified inventory from 1,684 to 1,733 ranked entries:
35 managed-endpoint lessons, 12 specialized network-evidence lessons, and 2
lessons on same-trunk inter-VLAN routing and saved-vs-simulated ping evidence.
The original question probe found incomplete or unrelated replies as well as
missing subjects. The twelve original English and Arabic phrasings are now
kept as a regression through the actual offline reply engine. The total is a
content count, not a guarantee for arbitrary questions.

## Comparing the count across releases

The release's 1,733 figure combined 545 legacy ranked records and 1,188 Study
lessons. A Study page count is narrower than that release total; compare
combined against combined, or Study against Study. No original Study module or
legacy ranked record was removed by the subsequent catalog extensions.

After the 107 design lessons and the 20 Packet Tracer planning lessons, the
Study catalog held 1,315 topics, or 1,860 records on the original combined
basis. The 18 additional export-evidence and modern networking lessons bring
those figures to 1,333 Study topics and 1,878 combined records. Translations
and aliases do not count as separate records. The 590 IANA assigned-number
references are searchable but excluded from the authored-total comparison.

Use the structural audit for the 545 legacy count, and
test/net_design_catalog_round_test.dart for the current composed Study and
unified-search counts. Dedicated regressions verify bilingual retrieval and
capability boundaries; a lesson, a decoded file and observed simulator
behavior are three different forms of evidence.
