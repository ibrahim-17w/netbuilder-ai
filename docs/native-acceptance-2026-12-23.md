# Packet Tracer native acceptance | 2026-12-23

An installed executable, a .pkt VERSION tag, a NetBuilder round trip, and a native observation are different evidence. Never infer compatibility across versions or claim that a modeled ping sent packets.

| Candidate | Native simulator build | Open | Save As | Reopen | Runtime traffic |
|---|---|---|---|---|---|
| NetBuilder-317-Two-Campuses.pkt (265217 bytes; SHA-256 BF8930E046F508F6A1D4A63CE7508361501BB4350005D4D9475B2F0C7C3A4441) | 9.0.0.0810 installed; UI session unavailable | unobserved for this exact hash | unobserved | unobserved | unobserved |
| offline-chat-2.pkt (current copy 159429 bytes; SHA-256 2A7E1225E40F4D8E24D5DFB08CE97987445D0ABE047D422765DA9B8EA826120B) | screenshot session; simulator build and file hash not captured together | user observed file by name | unobserved | unobserved | PC49 to PC92: 0/4; each PC to its own gateway: 4/4; reverse not tested |
| Other simulator builds | none observed in this pass | unknown | unknown | unknown | unknown |

## Run without changing an original

1. Copy the 317 file from Downloads to a temporary folder. Keep the original intact. Verify the source hash (PowerShell Get-FileHash). Launch the copy and record Help > About, file path, any warning, and whether 317 devices/315 links are intact. Save As a *different* temporary file, close it and reopen the saved copy. Record its hash separately; a new hash does not itself prove configuration loss.
2. After links converge, use Desktop > Command Prompt on the following simulated PCs. Confirm each destination with ipconfig first. Ping twice if resolving ARP took the first attempt; record both counts, never discard a result.
   - PC1_1 to 192.168.1.160 (PC1_160): expected reachable.
   - PC2_1 to 192.168.2.140 (PC2_140): expected reachable.
   - PC1_1 to 192.168.2.140 and PC2_140 to 192.168.1.1: expected isolated in both directions. The modeled fixture has two disconnected campuses; verify the source copy actually has that design before scoring. Timeout alone is not affirmative proof of intentional isolation.
3. For the reported campus fault, use a copy of Downloads/Telegram Desktop/offline-chat-2.pkt. Record PC49 -> 192.168.10.16 and PC92 -> 192.168.13.13 plus both gateway controls. R2's historical failure (0/5 to PC92) does not prove a missing gateway; do not add IPs on that evidence.
4. Record exact artifact hash, simulator build, endpoints, observation date, expected/actual results and diagnostic output separately. No native verdict until these observations exist.

## Small reproducible control (no routing, DHCP or external access)

Create two separate switches A/B with no inter-switch link. Attach A1/A2 to A, B1/B2 to B. Give A1/A2 192.0.2.1/24 and 192.0.2.2/24; B1/B2 198.51.100.1/24 and 198.51.100.2/24. Leave gateways blank. Save and reopen a disposable lab. Both within-switch pairs should reply; A1 to B1 and B1 to A1 should fail. This control distinguishes a broken test setup from isolation. It is not evidence about the 317 file.

## Android

No paired Android device appeared in adb devices -l in this pass; no APK was installed. On a paired, authorized device measure the same lab and build: warm-up once, then capture five runs each of pan, pinch-zoom, device-name search and image export. Report device, OS, build, per-operation median and worst observed latency, missed frames for gestures, and exported image dimensions. Do not substitute desktop timings or label an emulator a physical handset.

## Fresh automated reference candidate (not the pre-existing Downloads file)

The opt-in native_317_benchmark_test.dart produced NetBuilder-317-benchmark.pkt, SHA-256 CD80C2A8928FD7EEA5EC70F726DC21F3BE1A396DE09CD6AA040BA7A1AB5E290F (252395 bytes). NetBuilder reopened 317 devices and 315 links, checked saved coordinates for all 317, and matched all four modeled expectations above. Windows app-side timings: export 5274 ms, reopen/inspect 1051 ms. This is not a simulator or Android timing. Native open, native Save As/reopen and actual pings on this file are unobserved. The existing in-app 9.0.0 matrix has independent historical evidence for guest VLAN, DHCP relay and OSPF fixtures; this does not validate this file or other 9.x builds.

## Follow-up native-session check

The authorized Packet Tracer UI connection timed out again; no new runtime observations. Using copies only, run:

- Fresh 317-device benchmark: on PC1_1, run `ping 192.168.1.160` and `ping 192.168.2.140`; on PC2_140, run `ping 192.168.2.1` and `ping 192.168.1.1`. Expected: reply, timeout, reply, timeout respectively; copy the actual counts, plus Help > About and whether Save As then reopen succeeded.
- Original lab copy: PC49 `ping 192.168.10.16`; PC92 `ping 192.168.13.13`. Record both counts and their gateway controls separately. The prior PC49 failure is historical, not a new test.
- The persistent Downloads copy and the fresh benchmark are distinct fingerprints. If the fresh benchmark temporary file is gone, regenerate it with NETBUILDER_RUN_317_BENCH=1 and capture the new hash.

## Opt-in local Android aggregate

After one warm-up, take five trials. Define pan/zoom duration as gesture start to visually settled canvas, search as submit to visible results and export as tapping export to completion. Use the same gesture and synthetic fixture each trial. Use a local screen recording or stopwatch; keep raw data local. After the operation sequence, read TOTAL PSS (KiB) from `adb shell dumpsys meminfo com.netbuilder.net_builder` on a specifically authorized physical handset and divide by 1024 for MiB. Do not run on a personal phone without permission; no paired device was found in the prior pass. Do not report emulator numbers as physical.

Pass only numbers to `tool/summarize_android_benchmark.ps1`; it prints JSON locally, sends nothing and includes only median/max/count and non-identifying benchmark metadata. Example with synthetic input (not a measured result):

```powershell
.\tool\summarize_android_benchmark.ps1 -DeviceKind emulator -AndroidApi 35 -AppBuild 14 -DeviceCount 317 -PanMs 60,62,55,80,73 -ZoomMs 81,84,76,77,90 -SearchMs 44,41,42,47,45 -ExportMs 720,698,710,788,724 -PssMiB 160,165,163,162,167
```

## Machine-readable acceptance contract

native-317-expected.json drives the automated application-side checks and preserves their order. Bind runtime observations to the exact generated artifact SHA-256 and simulator build. The contract contains only synthetic endpoints and expectations, no captured session output. The authorized remote UI tool is currently unavailable, so this pass did not run Packet Tracer.
Authorized Packet Tracer UI was subsequently available to call but timed out before observation. Native status is unchanged.

## Native title observed on December 23 (317-device reference)

The fresh local export at SHA-256 CD80C2A8928FD7EEA5EC70F726DC21F3BE1A396DE09CD6AA040BA7A1AB5E290F (252395 bytes) was passed to the installed 9.0.0.0810 executable in an isolated process. Its native window title later showed Cisco Packet Tracer followed by the exact temporary artifact path. This supersedes the earlier **open unobserved** entry for this fingerprint: native open/title is now observed. The visual canvas, absence of warnings, Save As, reopen and actual ping replies were not independently observed; the UI inspection timed out. No real network traffic was generated. A non-overwriting identical copy is in Downloads as NetBuilder-317-Campus-Lab-CD80C2A8.pkt.

From PC1_1 confirm target addresses with ipconfig on the destinations; try ping 192.168.1.160 (within campus, expected replies) and ping 192.168.2.140 (other disconnected campus, expected timeout). These expectations are still modeled, not actual replies.
