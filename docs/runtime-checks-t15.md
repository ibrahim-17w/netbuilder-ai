# T15 runtime checks — scripted protocol

The automated suite proves structure, parity and grading. It cannot prove
that a generated file *runs* in Packet Tracer or that a model provider
answers correctly — those need a desktop session with Packet Tracer (and,
for the provider smoke, a configured key). This document turns the
remaining manual checks into a single sitting of about 30 minutes.

Record for every check: Packet Tracer version (`Help > About`),
the generated file's SHA-256 (NetBuilder shows it in the build evidence),
and the raw outputs below. A check passes only on the stated evidence —
never on "the links are green".

## A. AAA login (not yet observed live)

1. Build a small lab: R1 + SW1 + PC1 + Server0 (AAA) with `aaa new-model`,
   a local user, and SSH or console login enabled, via NetBuilder chat.
2. Open the generated `.pkt` in Packet Tracer 9.x, Realtime mode.
3. On the router console: `enable`, then `show running-config | include aaa`.
   Pass: `aaa new-model` and the local user line are present verbatim.
4. From PC1 ping R1's gateway, then log in to R1 with the configured
   credentials (username/password prompt, not bare `enable`).
   Pass: ping replies **and** the credential login succeeds; a wrong
   password is rejected.
5. `show users` on R1. Pass: the session from step 4 is listed.

## B. Inter-VLAN routing (not yet observed live)

1. Build: R1 (router-on-a-stick, subinterfaces .10/.20), SW1 trunking
   VLANs 10+20, PC-A in VLAN 10, PC-B in VLAN 20, correct gateways.
2. In Packet Tracer: `show vlan brief` (SW1 — both VLANs active, trunk port
   correct), `show interfaces trunk` (Gi0/1 trunking, 10/20 allowed),
   `show ip route` (R1 — both subnets present, `C`).
3. PC-A: `ping <PC-B IP>`. Pass: 4/4 replies, TTL decremented (routed, not
   same-broadcast). PC-A ping its gateway and PC-B ping its gateway also
   pass (controls).
4. Negative control: shut one subinterface; PC-A↔PC-B must fail. Restore.
   Pass requires both the positive and negative result.

## C. Serial link clocking (not yet observed live)

1. Build: R1—R2 over a serial cable (DCE end chosen in NetBuilder preview),
   each side addressed /30, OSPF or static routes both ways, PC on each LAN.
2. On the DCE router: `show controllers serial0/0/0` (or the used slot).
   Pass: clock rate is set on the DCE side only.
3. `show ip interface brief` both routers: serial interfaces `up/up`.
4. PC1 ping PC2 across the serial link. Pass: replies with TTL decremented
   by the routed hops; `show ip route` on both routers shows the remote LAN.
5. Negative control: remove the clock rate; the link must drop. Restore.

## D. Live provider smoke (fakes only today)

Requires a real Gemini or OpenAI-compatible key in Settings.

1. Settings → AI provider: **Save + test provider**. Pass: success status,
   no key material in diagnostics export afterwards (check the exported
   archive contains no `AIza…` string).
2. Chat: `Build a small office: 2 routers, 2 switches, VLAN 10 staff and
   VLAN 20 guests, DHCP on VLAN 10, OSPF`. Pass: plan matches the brief
   with no clarification re-asks; Outcome card shows requirements satisfied.
3. Chat: `PC1 cannot ping the server but can ping its gateway. Why?`
   Pass: answer names the likely layer (routing/ACL/service) and asks for
   evidence instead of inventing a config.
4. Chat in Arabic: `ابني شبكة فيها راوترين وثلاثة سويتشات و10 أجهزة` —
   pass: counts read as 2 routers / 3 switches / 10 PCs.
5. Turn on **Private mode** and repeat step 3. Pass: answer still arrives
   (offline assistant), the Assistant pill reads `offline (private)`, and
   no provider request is made (status pill tooltip explains the pause).

## E. Pilot session sheet

Run `pilot/README.md` T0–T6 with 3–5 first-time testers on the signed
Windows package, then the learner session. Fill `pilot/scorecard.csv`
(one row per person) and `pilot/learner-checklist.csv`; summarise with
`python pilot/summarize_metrics.py pilot/scorecard.csv`. Record the exact
wording of every question the assistant misses — those sentences become
golden-benchmark rows before any new topic is added.

## F. Clean-machine gate

On a clean Windows VM (no Flutter, no Python): run
`packaging/build_installer.ps1 -RequireSignature` (needs the signing
certificate), then `packaging/test_install.ps1` and
`packaging/test_upgrade.ps1`. Verify the installed APK path separately:
`packaging/verify_apk_signing.ps1` must report RELEASE-SIGNED.
