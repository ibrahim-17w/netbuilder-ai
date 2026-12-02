# Reliability validation: export integrity, device counts and the harvested device library

Checkpoint before the reliability pass: commit `3fe6840` on
`origin/p3-product`. The reliability work is commit `2d210ba`; the device
library expansion in this report is the working-tree change that follows it.

## 1. Reliability fixes

### Silent device/link loss

`sidecar/pkt_builder.py` skipped any device with no template and still
reported a successful file. It now returns structured `missingDevices`,
`missingLinks`, `modelSubstitutions`, `interfaceRemappings`, plus a status:
`VALID`, `VALID_WITH_WARNINGS`, `EXPORT_INCOMPLETE`, or `INVALID`.
`generate_pkt_file` refuses an incomplete export by default
(`allow_incomplete=True` opts in), so the reported 50-planned/46-exported
result is now a precise error naming every missing device.

### Export verification

The exporter writes a temp file, decrypts it, checks device/link counts and
every device name against the report, and only then replaces the target. A
file that does not match is rejected and removed.

### Device-count interpretation

Connection phrases with a destination are distribution, not inventory:
"connect 5 PCs to Switch 1" does not alter the stated PC total.
"connect two routers over a serial WAN" remains an inventory request. The
exact reported 3 routers / 6 switches / 25 PCs / 8 laptops / 4 servers /
4 printers brief is pinned in `test/device_count_distribution_test.dart`.

### Preview

The built-in viewer says it draws the approved plan at the build's positions
and that an incomplete export can contain fewer devices. It has a
fit-to-screen control with a readable minimum zoom; pinch/pan and all 14
layouts are unchanged.

## 2. Device library expansion from `test.pkt`

The user supplied `test.pkt` (17 devices, no links). Thirteen device types
were already in the library. Harvesting it added four real Packet Tracer
device blocks:

| Model | Ports found | Use |
| --- | --- | --- |
| `Printer-PT` | `FastEthernet0` | Printer, cabled and addressed |
| `TV-PT` | coaxial port (unnamed) | Placed; no cable template |
| `WiredEndDevice-PT` | `FastEthernet0` | Wired generic endpoint |
| `WirelessEndDevice-PT` | wireless ports (unnamed) | Placed wirelessly |

The bundled library now has **122 device models and 10 link templates**.
`sidecar/pkt_templates/manifest.json` records the user save with its hash;
the original path is not committed. The generated catalog
(`assets/packet_tracer/catalog.json`, `catalog_data.dart`,
`pt_catalog_data.py`) was refreshed, so `Printer-PT` now has a real variant
instead of an empty one.

Cable audit: 298 saved `.pkt` files were scanned for link templates (18 were
unreadable). The only media present are `eCopper`, `eSerial`, `ePhoneLine`,
`eCoaxial`, `eOctal`, `eCustomIOLink`, `eUsb` and `eFiber`. None defines a
console, wireless-association or additional coaxial link template, so the
library keeps its 10 real templates and a request for an unavailable medium
still fails explicitly rather than being silently dropped.

### Newly usable device kinds

- `printer` - supported offline and in the Dart builder (real template).
- `tv` - supported offline (template was missing before).
- `meraki-server` - Meraki dashboard host; placed and cabled, no IOS config.
- `wired-end-device`, `wireless-end-device` - generic PT endpoints.
- `analog-phone`, `voip-adapter` - moved out of the unsupported list; real
  templates, offline build only.
- `mcu`, `sbc` - control and single-board computers; real templates, offline
  build only.
- `cell-tower`, `central-office` - telecom templates, offline build only.

Nine kinds are in `offlineOnlyDeviceKinds` / `OFFLINE_ONLY_DEVICE_KINDS`:
`meraki-server`, `wired-end-device`, `wireless-end-device`, `analog-phone`,
`voip-adapter`, `mcu`, `sbc`, `cell-tower` and `central-office`. They compile
into offline `.pkt` files, and a live Packet Tracer run reports `offline_only`
rather than substituting a different device.

Everyday names were added for NAS/network-attached storage, multifunction
printers, NGFW/UTM security appliances, ONT/broadband/fibre modems,
televisions, protocol analyzers/packet captures, PDUs/UPS units, desk phones,
wired/wireless clients and WiFi access points. Multi-word names survive the
number-word bridge: `single board computer` is read as an SBC, not as a PC.

## 3. Test execution (this machine, 2026-11-06)

```
cd sidecar && python -m pytest -q
# 632 passed in 151.56s

flutter test
# 2890 passed, 0 failed

flutter analyze <changed Dart files>
# No issues found!
```

New or changed coverage:

- `sidecar/test_export_integrity.py` - printer now builds and verifies on
  disk; a deliberately unknown device is still refused explicitly, including
  its dropped cable; 50-device plan with printers is complete.
- `sidecar/test_generation_scenarios.py` - all 20 scenarios; scenarios 15
  (printers) and 20 (complex 50 with printers) now complete.
- `sidecar/test_device_palette.py` - all offline-only kinds, including the
  nine current ones, compile from real templates.
- `test/device_vocabulary_coverage_test.dart` - each everyday equipment name
  produces exactly one node of its kind, and the four new template-backed
  kinds keep their real model names (`MCU-PT`, `SBC-PT`, `Cell-Tower`,
  `Central-Office-Server`).
- `test/harvested_device_kinds_test.dart` - the parser recognizes the new
  kinds; the bundled library contains `Printer-PT`; a router/switch/printer
  plan builds in the Dart compiler with 3 devices and 2 links.
- `test/chat_plan_repair_test.dart` - an oversized printer plan is no longer
  blocked for a missing template, only by its real size/link blockers.

### The 20 scenarios

| # | Scenario | Result |
| --- | --- | --- |
| 1 | 1 router, 1 switch, 5 PCs | PASS |
| 2 | 1 switch, 10 PCs | PASS |
| 3 | 2 switches connected | PASS |
| 4 | 2 routers, serial cable | PASS |
| 5 | 3 routers in a chain | PASS |
| 6 | Small office with DHCP | PASS (structural) |
| 7 | Small office with DNS server | PASS (structural) |
| 8 | AAA authentication | PASS (structural) |
| 9 | Two LANs with static routing | PASS (structural) |
| 10 | Three routers with static routes | PASS |
| 11 | Multiple switches with VLANs | PASS (structural) |
| 12 | Inter-VLAN routing | PASS |
| 13 | OSPF | PASS (structural) |
| 14 | Multiple servers | PASS |
| 15 | Printers | PASS - 6/6 devices, 5/5 links |
| 16 | Laptops | PASS |
| 17 | Wired + wireless | PARTIAL - no wireless link template; every device is built or named missing |
| 18 | 30 mixed devices | PASS |
| 19 | Exactly 50 devices | PASS - 50/50 devices, 47/47 links, disk read-back |
| 20 | Complex 50 with printers | PASS - 50/50 devices, 47/47 links |

## 4. Remaining limitations

1. **Packet Tracer runtime is only partly tested.** DHCP release/renew,
   OSPF adjacency, show-command output and ping were executed live on
   2026-11-30 (section 5). AAA login, inter-VLAN pings and serial-link
   clocking were not executed in this pass. Structural tests still prove
   plan, port assignment, config text and file contents only.
2. **Wireless association is not buildable.** There is no wireless `LINK`
   template. `WirelessEndDevice-PT` and the TV template have unnamed wireless
   or coaxial ports, so they are placed but cannot be cabled.
3. **Nine kinds are offline-only.** The live executor has no taught palette
   path for the Meraki server, either end device, the analog phone, the VoIP
   adapter, the MCU, the SBC, the cell tower or the central office; a live run
   reports `offline_only`.
4. **The viewer still draws the plan.** It now says so; verified file counts
   are in the export report.
5. **Configuration validation is structural.** `ValidatorService` keeps its
   IP/subnet/gateway checks; the scenarios assert generated commands, not
   device execution.
6. **The 50-device cap is a planner limit.** The Python compiler does not
   impose one; requests above 50 through the planner were not separately
   tested.

## 5. Manual Packet Tracer checks

Observed on 2026-11-25 with Packet Tracer 9.0.0: a generated nine-device
lab (2x 2911, 2x 2960-24TT, Server-PT, 4x PC-PT) and a generated 50-device
lab (10 routers, 10 switches, 20 PCs, 10 printers, 49 cables) both open from
the OS association, draw every device with its label and model, and show a
green link light at both ends of every cable - including the dashed
crossover between the routers. That is the open-and-render gate only.
The DHCP/OSPF runtime checks are recorded below; the same runtime
confirmation for the other scenarios is still required.

1. Open a generated printer lab and confirm the printer has `FastEthernet0`,
   its cable is present, and its IP Configuration panel is filled.
2. Open the 50-device printer scenario and confirm 50 devices and 47 cables
   on the logical canvas.
3. Confirm DHCP leases (scenario 6) and OSPF/static routes (9/13) — both
   are recorded below; AAA login (scenario 8), inter-VLAN pings (12), and
   serial link clocking (4) still need separate runtime observations.
4. Confirm the TV and wireless end device appear when placed, even though
   they cannot be cabled by the compiler.

### Guided guest VLAN runtime check

Packet Tracer 9.0.0 on Windows, November 30, 2026.

| Revision | SHA-256 prefix | Simulator evidence |
| --- | --- | --- |
| Bundled starter | `96fa0cb0ffcf` | `PC-GUEST-1` pinged `192.168.20.12` and received 0 of 4 replies. |
| NetBuilder repaired copy | `e2944950aad7` | Packet Tracer reported successful ICMP PDUs from `PC-GUEST-1` to `PC-GUEST-2` and from `PC-STAFF-1` to `PC-STAFF-2`. |

The two guest hosts are on the same VLAN and subnet. This lab checks
forwarding across the trunk. DHCP relay and OSPF adjacency are recorded in
the next section; AAA, inter-VLAN and serial-clock scenarios still need
separate runtime observations.

### Guided DHCP relay and OSPF runtime checks

Observed on 2026-11-30 with Cisco Packet Tracer `9.0.0.0810` on Windows.
Fresh copies were placed in the ignored `build/live-pt-20261130/` directory.
Each file was hashed before it was opened and again after the run. All four
hashes were unchanged, so the observations below belong to exactly the
listed bytes. These are live simulator observations. They are separate from
the saved-configuration decode and grading evidence elsewhere in this
report, and no live result is inferred from saved configuration.

| Case | File | SHA-256 before and after |
| --- | --- | --- |
| DHCP relay, broken | `dhcp-broken.pkt` | `b579b6ca4643dc1acdb74ae05146d54bdd3f65c468b08e3ef71377897a9b7627` |
| DHCP relay, repaired | `dhcp-repaired.pkt` | `a4d0cbe200466ddbe63e9fd420ac7fbee2e6b558e3f03901a503f4bfe9a6d2d6` |
| OSPF, broken | `ospf-broken.pkt` | `a73cfd9ef1d0e73d0b03516e62b9ab0d98cd2a281ccb6aa30b37c010bb1d9421` |
| OSPF, repaired | `ospf-repaired.pkt` | `eba759ba5b3a7c603792d7d1ba6419f8beb00041a085a174a634e648105b0220` |

The earlier `84c91f04e62b511b...` repaired-DHCP value named a different
local copy and is superseded by the `a4d0cbe20046...` bytes above. Both
pairs were opened in Realtime mode. The broken copy was not edited in the
simulator; the repaired copy was produced in NetBuilder before this run.
Raw OCR transcripts, command lists and before/after hashes are kept with
the ignored run artifacts in `build/live-pt-20261130/`.

**DHCP relay.** The client PC was set to DHCP, the lease was released and
renewed on the repaired copy, and `ipconfig` and `ping 192.168.60.1` were
read from its Command Prompt. Commands:

```
ipconfig /release
ipconfig /renew
ipconfig
ping 192.168.60.1
```

| Case | Client address | Default gateway | Gateway ping |
| --- | --- | --- | --- |
| Broken | `169.254.208.161/16` (APIPA, no lease) | none | No echo reply; `Request timed out.` The latest OCR slice was truncated before the summary, so the parser reports `inconclusive`, not a pass. |
| Repaired | `192.168.60.51/24` after release/renew | `192.168.60.1` | `Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)`; parser `passed`, `ttl=255` |

The broken `ipconfig /renew` output was `DHCP request failed.` followed by
`IP Address......................: 169.254.208.161`, mask
`255.255.0.0`, and no default gateway. That is a DHCP failure, not a
routing failure. The repaired run released `0.0.0.0`, renewed to
`192.168.60.51/24`, and answered all four gateway pings.

**OSPF transit area.** On each router the check ran `enable`, then
`show ip ospf neighbor` and `show ip route`. Connectivity was tested from
`PC1` (`192.168.10.10`) to `PC2` (`192.168.20.10`). Commands:

```
enable
show ip ospf neighbor
show ip route
ping 192.168.20.10
```

| Case | R1 neighbor | R2 neighbor | Remote LAN route | PC1 to PC2 |
| --- | --- | --- | --- | --- |
| Broken | no neighbor rows | no neighbor; repeated `%OSPF-4-ERRRCV ... mismatch area ID ... from 10.0.0.2` | absent on both; only connected routes | `Reply from 192.168.10.1: Destination host unreachable.` A completed attempt in the same transcript read `Sent = 4, Received = 0, Lost = 4 (100% loss)`; the latest OCR slice was truncated, so that slice is `inconclusive`, and the complete attempt is `timeout` with 0 echo replies. |
| Repaired | `192.168.20.1` `FULL/DR` on `Fa0/1` | `FULL/BDR` on `Fa0/1` (OCR rendered the neighbor ID as `192.168.110.121`; expected `192.168.10.1`) | `192.168.20.0/24 via 10.0.0.2` on R1; `192.168.10.0/24 via 10.0.0.1` on R2 | `Packets: Sent = 4, Received = 3, Lost = 1 (25% loss)`, `ttl=126`; parser `passed`, `partial=true` |

The OSPF broken ping never produced an echo reply from `192.168.20.10`;
the unreachable line came from `192.168.10.1`, the router, and cannot
count. The repaired run's completed 3-of-4 result demonstrates
reachability with 25% loss, not a timeout; the parser reports the loss
percentage in its note. The initial loss is recorded as observed. The
saved-configuration audit independently shows the same fault and repair:
the broken R2 advertises the transit link in area 1, while the repaired
copy uses area 0 on both routers.

No Packet Tracer sign-in, license, or file-open prompt blocked this pass;
no credentials were entered or stored by NetBuilder. The saved-file
decode, audit and grading claims are separate from these runtime
observations and are not inferred from them.

### Larger campus and three-site exports

The regression test plans from written requests, compiles an offline Packet
Tracer save and audits the saved bytes.

| Lab | Devices | Cables | Saved checks |
| --- | ---: | ---: | --- |
| Three-site services and redundant WAN | 48 | 46 | Named equipment and exact cable endpoints, OSPF on all three routers, five VLANs with the server VLAN restricted to HQ |
| Campus | 75 | 74 | OSPF on three routers, every PC access port in VLAN 10 and every server access port in VLAN 30 |
| Large campus | 118 | 117 | OSPF on four routers and the same per-port VLAN checks |

The test records the unsupported literal `IP Phone-PT` and explicitly chooses
`7960` for the three-site fixture. All three cases check the saved VLAN
database and look for reused physical ports. Native Packet Tracer 9.0.0 loaded
the 75-device and three-site files before the VLAN database correction. An
HQ-to-East ICMP probe failed on that three-site revision. The corrected files
pass the saved checks and still need native forwarding verification.

Set `NETBUILDER_KEEP_COMPLEX_LABS=1` when running
`flutter test test/complex_packet_tracer_workflow_test.dart` to retain the
exports under `build/pilot-labs`.

### Packet Tracer file compatibility matrix

`NetBuilder` reports the version recorded in the `.pkt` container and
separates four claims: container decode, device/config inventory, rubric
grading, and native Packet Tracer verification. A file can decode while
some devices or settings remain unreadable, so these columns are not
interchangeable.

| Version | Decode | Inventory | Grading | Native simulator |
| --- | --- | --- | --- | --- |
| 7.3.0 | Read (48 local training labs, prior pass) | Read | Not verified | Not verified |
| 7.3.1 | Read (same prior pass) | Read | Not verified | Not verified |
| 8.0.0 | Read (same prior pass) | Read | Not verified | Not verified |
| 8.0.1 | Read (same prior pass) | Read | Not verified | Not verified |
| 8.2.0 | Read (same prior pass) | Read | Not verified | Not verified |
| 9.0.0 | Verified | Verified | Verified on local lab fixtures | Observed in Packet Tracer 9.0.0 (guest VLAN, DHCP relay and OSPF checks above) |
| 7.2.1 and earlier | Not verified | Not verified | Not verified | Not verified |

The 48-lab decode/inventory result is prior evidence from a local
training library, not a claim about every file from those releases. All
`.pkt` files in this checkout that were checked during the current pass
record `9.0.0.0810`; the 7.2.1-and-earlier fallback has no verified sample
here. “Verified on local lab fixtures” means the bundled rubrics and
known-good/broken pairs, not a universal grading guarantee. Files without
version metadata are reported as `Unknown`; an unreadable or unsupported
container is rejected with its own guidance (for `.pka`, save a `.pkt`
from Packet Tracer first).

## 6. Recommended next steps

1. Harvest more user saves for missing models (wireless AP link blocks, TV
   coaxial cable, generic end-device ports).
2. Teach live palette paths for the offline-only kinds, or keep reporting
   `offline_only` honestly.
3. Add a PT-runtime integration test for DHCP/AAA/ping, marked separately
   from structural tests.
4. Surface `status`, `missingDevices` and `verification` in the build card.
