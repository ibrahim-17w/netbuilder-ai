# NetBuilder AI pilot kit

This folder is the runbook and metrics worksheet for a 3-5 person pilot of the
Windows tester package. The goal is not a general usability study. It is a
release gate: can someone who has never seen the repository install the app,
build a correct starter network, reopen it, and recover from a failure without
developer help?

## Before the session

1. Build a signed package with `packaging/build_installer.ps1 -RequireSignature`.
   For an unsigned internal dry run, omit `-RequireSignature` and expect
   SmartScreen to warn.
2. Run `packaging/test_install.ps1` and `packaging/test_upgrade.ps1` on the
   package.
3. Install Cisco Packet Tracer on the pilot machine if the session includes
   the autopilot. Offline planning and `.pkt` generation must work without it.
4. Give the tester `NetBuilderAI-Tester-Setup.exe`, `README-TESTER.txt`,
   `TESTER-RUNBOOK.md` (the tester-facing walkthrough of the offline-only
   path) and the SHA256 for the installer. Do not give them a checkout,
   Flutter, Python, or a pre-created API key.
5. Start a screen recording only with explicit consent. Record the app version,
   engine version, Windows version, and whether Packet Tracer was present.

## Session script

Use the tester's own words. Read only the task prompt; do not explain the UI
unless the tester is blocked for more than two minutes. Record the first
blocker, not the workaround you suggest.

| ID | Task | Start timing | Stop timing | Pass condition |
| --- | --- | --- | --- | --- |
| T0 | Install and open NetBuilder AI | Installer launches | First window is usable | App opens; no admin prompt; no missing-DLL dialog |
| T1 | Find what is missing on first run | Window is usable | Tester can name engine, model key, and Packet Tracer status | Readiness information is understandable without opening Settings |
| T2 | Build a small office LAN without an API key | Tester submits the prompt | A plan with the requested devices and links is shown | Plan is valid; no manual device/link repair |
| T3 | Add a guest Wi-Fi VLAN and keep the existing addressing | Tester submits the follow-up | Updated plan is shown and accepted | Existing devices/links remain; guest VLAN is present |
| T4 | Generate a `.pkt`, close the app, reopen the file | Generate starts | Reopened file shows the expected topology | Devices, links and addresses agree with the plan |
| T5 | Export diagnostics and identify the app/engine versions | Export starts | Tester can point to the archive and version fields | Archive is local; no secret is visible |
| T6 | Uninstall, then confirm whether saved work remains | Uninstall starts | Uninstall finishes | App removed; data-retention choice is clear |

If Packet Tracer is available, add one guided autopilot task after T4. Keep its
result separate: it exercises the GUI bridge, not offline planning.

### Optional guided troubleshooting task

Ask the tester to repair guest VLAN connectivity using **Practice Labs →
Guided troubleshooting**. Record whether they can find the starter, open the
saved repair, explain the failed objective, and use **Ask about this file**
without a prompt from the facilitator. After they restart NetBuilder, ask them
to reopen the case and identify which revision their evidence belongs to.

In Packet Tracer, record guest-to-guest ping results before and after the repair
and run a staff-to-staff control ping. The starter contains guest peers
`192.168.20.11` and `192.168.20.12`, and staff peers `192.168.10.11` and
`192.168.10.12`. Save these observations separately from the app's file score.
When recording a Chat issue, use the tester's exact phrasing. Have the tester
review any local export before sharing it.

## Short learner session (3-5 learners)

This 25-30 minute session is the learner-facing gate. Run it with a fresh app
profile for each person, after the install check. Do not use the tester's own
repository or Packet Tracer files.

Give one prompt at a time. Do not point at menus. Record the first independent
attempt; if the facilitator has to help, record `helped` and the exact step.

| Step | Prompt | Budget | Pass without help |
| --- | --- | --- | --- |
| 1. Find the starter | "Open Practice Labs and find the broken trunk starter you are asked to repair." | 3 min | The guided **Restore guest VLAN connectivity** case is open on its starter, with **Generate starting .pkt** visible. |
| 2. Explain a deduction | "Before repairing, explain one objective the starter misses or cannot prove, and the evidence you would need." | 4 min | Names a specific objective and its evidence without the facilitator reading the screen. |
| 3. Submit a repair | "Make the supported repair and submit a separate copy. Leave the original alone." | 10 min | **Create verified repair copy** completes; the result is saved as `*-repaired.pkt`; the original file is still listed. |
| 4. Timed exam | "Start the short CCNA practice exam. Stop when the timer ends; we are checking the gate, not your score." | remaining | While the attempt is active, scores, objective results, repair advice and explanations stay hidden. They appear only after **Finish exam** or timeout. |
| 5. Open a follow-up | "Open the follow-up lab the exam report recommends for your result." | 3 min | A recommended lab opens from the exam report; no search or facilitator help. |

Use **CCNA practice exam** for step 5 and choose the shortest form available.
The timed-lab path also hides the score until the attempt is finished. If
the learner finds a real defect, record it as a blocker, not as a failed
person.

Record these checks in `learner-checklist.csv` (one row per learner and
session). `dry-run-facilitator` is the local rehearsal row; it is not a
participant result and must not be counted in pilot totals. Keep using
`scorecard.csv` and `summarize_metrics.py` for the T0-T6 release gate; the
learner checklist does not replace them.

After the guided task, ask the learner to open the saved broken trunk in
**Analyze and fix → Review configuration or command output**, select **VLAN
trunk**, and enter VLANs 10 and 20. Ask them to name the switch and port,
preview the repair, and say what still needs to be checked in Packet Tracer.
If they have a lab of their own, offer the same task with that save.

Record the exact English wording of any question the assistant misses. Also
record the observed result when NetBuilder answers but the answer points to the
wrong device, asks for unnecessary evidence, or does not help resolve the fault.
Review the next batch against those examples before adding general topics.

### Local dry run

The facilitator dry run on Windows used the bundled trunk starter and the
same app build as the release gate. It verified that the starter is reachable
from **Practice Labs**, that **Create verified repair copy** produces a
separate `*-repaired.pkt`, that the missed objective names FastEthernet0/24
and its allowed VLANs, that the timed exam hides the score and objective
detail until the attempt is finished, and that the exam report opens the
recommended **Repair the guest VLAN trunk** lab. It did not recruit learners,
contact anyone, or produce participant feedback; those rows stay empty.

## Metrics

Definitions are fixed before the first session so results are comparable.

- **Time to first valid topology (seconds):** T2 start to the first plan that
  passes validation with the requested device and link counts. If the tester
  repairs the plan, stop at the first valid repaired plan and record
  `plan_manual_repair=yes`. A session that never reaches a valid plan is
  recorded as a failure, not as a long duration.
- **Plan needing manual repair:** `yes` when the tester had to add, remove,
  relabel, or readdress a device/link after generation, or when a validator
  reported a blocking issue. Cosmetic changes (moving icons, renaming a plan)
  do not count.
- **Crash-free session:** `yes` when there was no unhandled app exception, no
  app process exit, and no engine crash requiring a restart. A rejected model
  response, a wrong plan, or a recoverable validation error is not a crash.

Optional understanding columns, for the question "did it understand me?":

- **First plan correct:** `yes` when the first plan needed no correction at
  all. This is stricter than "no manual repair": a re-asked question or a wrong
  service role is a correction even when no device had to be edited by hand.
- **Corrections:** how many times the tester had to correct or re-ask before
  accepting the plan. `0` is the ideal.
- **Clarification re-asks:** how many questions the app asked that the tester
  had already answered.
- **Offline fallback:** `yes` when at least one reply came from the offline
  assistant because no model key was configured or the provider failed.
- **Time to first build (seconds):** from submitting the build request to the
  generated file being shown.
- **Unanswered questions:** questions the offline material could not answer,
  copied from the chat's own note. These are the corpus gaps, ranked.

Leave an optional column empty when it was not observed; the summarizer
reports only the metrics that have data. An invalid value (for example
`corrections=abc`) is rejected rather than silently ignored.

Enter one row per tester in `scorecard.csv`. Use `yes`/`no` (or `1`/`0`) for
the two repair/crash columns; an empty value is rejected rather than counted as
a success. `tasks_completed` is 0-7 for T0-T6. Leave `first_topology_seconds`
empty only when the tester never reached a valid topology; the summarizer
counts that row as a failure, not as missing time.

Summarize a completed sheet:

```powershell
python pilot\summarize_metrics.py pilot\scorecard.csv
```

The script prints participant count, mean and median time to first valid
topology, manual-repair rate, crash-free rate, and any blocking issues. It does
not upload or transmit the sheet.

## After the session

- File a reproducible defect for every blocker with the diagnostics archive,
  app/engine versions, and the task ID.
- Do not count a missing API key as a product failure for offline tasks; count
  it as an instruction/readiness issue instead.
- Re-run the affected task after a fix. Update the sheet, do not overwrite the
  original observation.
- A broader release needs every blocking defect fixed, no secret in any
  exported archive, and the clean-install/upgrade tests passing on the final
  package.
