# UI redesign (2026-12-11)

The app's screens were decluttered without removing features. The theme
system (`AppTheme` / `AppKit` / `AppPalette`) was kept - the problem was
information architecture and equal-weight controls, not the visual language.

## Navigation: five primary places

`AppDestination.primary` is Chat, Plan workspace (Network), Saved networks
(Library), Practice labs, Memory - the same five on the desktop sidebar,
the compact rail, and the phone bottom bar (now fixed; it used to append
the current destination and rearrange itself). Settings keeps its app-bar
gear.

The secondary destinations `analyze`, `files` and `importPkts` still exist
and are still reachable everywhere they were (action search, capability
registry, chat tools, slash skills); they are doors inside the primary
places now:

- **Analyze and fix** - from the open network's status strip
  (`BuildWorkspaceScreen.onOpenAnalyze`), from the Network empty state when
  no plan is open, and from chat/hub as before.
- **Packet Tracer files** and **Open & inspect .pkt** - from the Library
  (Saved networks) overflow menu (`onOpenFiles` / `onInspectPkt`).
- Navigation highlights the primary place via `AppDestination.navDestination`.

## Screen changes

- **Shell** - AppBar title only (the one-line description duplicated most
  screens' own headers); the Engine pill is gone from the AppBar (engine
  state is the sidebar/rail dot and the hub's engine actions; the Assistant
  pill stays); the hub is labelled "Search actions" - a palette, not the
  primary navigation. The first-run tour still ends by opening it.
- **Chat** - the conversation list no longer auto-opens on wide windows
  (collapsed rail + Chats button instead); the composer shows at most one
  accessory row at a time (plan prompt and pending attachments suppress
  quick replies, as the skill menu already did).
- **Plan workspace** - the embedded second Chat phase is removed; "Ask in
  chat" / "Ask about the findings" open the one chat destination for the
  plan's conversation.
- **BuilderDetail** - one scroll of ~17 panels is now Build / Details /
  Advanced tabs. Build: validator and open questions (always visible), the
  run panel (PT Autopilot Start is the one filled primary; GNS3, cables-only,
  offline generate and verify are outlined secondaries), a compact run
  control (Pause/Resume + STOP) shown only while a run is live or paused,
  Audit, build evidence, verification report and the execution log.
  Details: the compiled-locally banner, generated config, topology listing
  and the repeat-run safety note. Advanced (developer/sidecar tools, all
  preserved): sidecar status, diagnostics, web search, PT click calibration,
  teaching-loop corrections, AI fix suggestions, teach-a-correction, and the
  run control.
- **Topology preview** - AppBar keeps Undo/Redo, Edit/Done and Save; packet
  simulation and engineering-doc export moved to the overflow menu; the four
  stat tags merged into one status line.
- **Packet viewer** - tool chips stay chips (a labelled segmented control
  overflows compact phones; chips wrap and the diagram keeps its height).
- **Library (Saved networks)** - toolbar is search + status + refresh +
  overflow (blueprints, import project, file doors, sort). The empty state
  leads with the empty state; generated-file history sits below it.
- **Practice (Labs)** - a landing lists the four lab kinds; each kind
  (break-fix, guided troubleshooting, graded challenges, guided plan labs)
  is its own screen with a back row. Exam/study/file-workspace/custom
  actions and the EN/AR toggle are unchanged.
- **Memory** - Clear-all-memory moved from the header to the Tools danger
  panel where it was already duplicated; Refresh is an icon button; the
  banner is one dense line; the seven tabs are a scrollable chip row
  instead of a segmented control that squeezed labels on phones. Fixed:
  "Add your own" concept is reachable with zero concepts.
- **Settings** - a section list (AI provider, Assistant style, Where builds
  go, Drawing style, Privacy and automation, Appearance, About) opens one
  short page per group instead of seven stacked sections. The two
  assistant-style panels merged into one. Fixed: "Browse available models"
  now applies the chosen model, like the detect-and-choose icon.
- **Packet Tracer files** - Open + analyze is the one filled primary;
  Inspect/Open+backup/save-as are outlined; the duplicate always-visible
  Stop button was removed (Stop is offered while an analysis runs).
- **Import** - "Open .pkt in viewer" opens the file already picked for
  audit/diff/grade instead of asking for it again. PktFiles now passes the
  open plan to the viewer instead of dropping it.
- **Blueprints** - tapping a row creates a project from it (the popup
  keeps Create/Edit/Delete).
- **Toolkit** - rail groups: Calculate / Check / Export; rail narrowed.

## Intentional label consolidations (features kept)

"All features" -> "Search actions"; navigation group headings removed;
BuilderDetail's separate Pause-the-run / Emergency-stop panels merged into
one Run control (same buttons and handlers); Memory's "What it learns"
banner shortened; Home's Sort chip became a checked item in the overflow
menu; topology stat tags merged into one line; PktFiles' second Stop
button removed (the contextual Stop analysis remains).

## Packet Tracer workspace pass (2026-12-12)

The preview now behaves like Packet Tracer's workspace, on the existing
canvas/catalog/reasoner (no new engine):

- **Link-state lights** at every cable end (green dot / red triangle /
  neutral), computed by `ptLinkEndState` from addressing plus observed
  shutdowns in the viewer.
- **Device panel on tap** (view and edit mode): interfaces with states,
  generated CLI with a plain-English explanation, endpoint IP settings for
  hosts, and Ask NetBuilder quick actions into a prefilled chat. The
  viewer sheet gained the same configuration explanation.
- **Bottom palette** in edit mode: Auto-Connect + cable-kind toolbar in
  workspace colours (direct wiring when a free compatible pair exists,
  editor otherwise) and device-category tiles with tap-to-place.
- **Simulation**: animated packet envelope along the active hop and a
  Simulation events list in the trace bar.
- **Practice a fault on this network** from the preview overflow, using
  the existing dynamic break-fix generator on the current plan.
- **Glyphs** extended: laptop, printer, phone, hub/bridge.

## Workspace parity II (2026-12-12)

- **Palette drag-and-drop**: device tiles drag onto the canvas and land
  where dropped; cable tiles dragged onto a device start the connection
  from there with that kind pending. Tap-to-place/tap-to-connect remain.
- **Note and rectangle tools**: tap-to-pin notes and two-tap labelled
  rectangles, painter-rendered, persisted as `pt-note:`/`pt-rect:` plan
  notes.
- **Live mirror**: overflow sheet polling the sidecar every 3s - latest
  run screenshot, phase, current action, devices done, inventory counts.
- **Build coach**: workspace strip tracking Design → Checks → Built →
  Verified from readiness, record status and build-job history.
- **Runtime-proof guidance**: Project Checks previews now name the live
  evidence to capture (DHCP lease, OSPF adjacency, HTTP service).

## Verified

`flutter analyze` clean; the full widget/unit suite passes, including new
coverage in `test/ui_redesign_test.dart` for the navigation contract and
`test/pt_link_state_test.dart` for link-state rules.
RTL, phone-width and 1.6x text-scale widget tests pass on the redesigned
screens.
