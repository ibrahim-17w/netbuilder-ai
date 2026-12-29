# NetBuilder release checks and capability boundaries

This checklist is internal. The local implementation and its test suite do
not authorize building, publishing, migrating a hosted database, or changing
live network equipment.

## Installation, data and support
- **Android**: Use the highest version code actually distributed on any ABI
  or channel, then verify the signed, non-debuggable universal candidate.
  Rehearse an ARM64 upgrade from a real distributed predecessor; confirm
  existing app history remains available. Interrupt, resume, and cancel the
  update with low storage and unreliable networking. Verify input-file order
  after opening two files before and while NetBuilder is ready.
- **Windows**: On a disposable standard-user VM, test a clean installation,
  a genuine approved predecessor-to-candidate upgrade, a deliberately bad
  payload, interrupted activation/recovery, and ordinary uninstall. Verify
  the previous executable is re-usable after a failed upgrade. The automated
  portable-payload test preserves a synthetic SQLite file in the install
  tree; it does not prove the installed UI migrated a real legacy history.
  Rehearse that with a synthetic app Documents/netbuilder/memory.db in the
  disposable account, never the maintainer's normal profile.
- **Site/admin**: Apply the app-report counter only in authorized staging.
  Submit a synthetic category-only report and synthetic edited transcript,
  confirm both receipts, same-ID retry, rate limit, signed-out denial, and
  no transcript in ordinary exports. Verify expiry and the approved purge
  job before public app uploads. Check signed installer identity and the
  same-origin website feed against the release artifact record.

## Lab truth, knowledge and practice
- File readback, save-destination readback, modeled service behavior and
  test runs in Packet Tracer are separate gates. Record the actual file and
  application version. Preserve the original when repairing or verifying.
- The app can read agreed BGP IPv4 prefix-list rules, scoped DHCP relay and
  pool/trunk/return evidence, NAT flow mappings and reverse observations,
  QoS class counters, and receiver-side IPv6 RA/DHCPv6 observations. None of
  these readers proves live forwarding, traffic delivery, or complete vendor
  implementation. Basic RIP and OSPF checks do not emulate a full control
  plane. Per-VLAN STP is modeled from explicit bridge, link and port facts.
- Full BGP policy and inter-area OSPF, overlay/cloud routing, wireless
  handoff/airtime, and vendor-specific packet scheduler emulation remain
  distinct future coverage, not hidden behind green checks.
- Review source scope and staleness before promoting new knowledge. New
  assessments and drills are independent practice, not a Cisco certification.
  A sample or authored regression set is not an unseen benchmark.

## Usability and support pilot
- Follow docs/physical-device-performance.md on a representative low-end
  phone and Windows laptop. Capture startup, typing, canvas performance,
  background/resume, and low-storage recovery. Do not publish a speed claim
  from widget tests or synthetic inputs.
- Verify TalkBack, keyboard-only navigation, mixed Arabic/CLI, non-color
  status, text scaling, and topology alternatives with users and devices.
- Run pilot/TESTER-RUNBOOK.md with first-time learners, and
  pilot/SENIOR-BENCHMARK.md with independent engineers. Do not use fixtures
  from the app's own knowledge base as blind cases. Do not claim an app-wide
  skill level from a rehearsal or small targeted test set.
