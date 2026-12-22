# NetBuilder offline topology performance profile

Each run recreates a synthetic wired LAN at **50, 150, and 300 devices**. The versioned fixture uses one router, linked access switches, physical access ports that do not repeat, one address per host, and seeded layout/port variation. It reads no user project, credentials, preferences, files, or remote service. It never starts Packet Tracer, GNS3, the engine, or sends packets.

From the NetBuilder checkout on Windows:

~~~powershell
.\tool\with_flutter_lock.ps1 flutter test --no-pub --concurrency=1 --reporter=expanded --dart-define=NETBUILDER_PROFILE_REPORT=true test/offline_topology_profile_test.dart
~~~

On other platforms use the same command starting with `flutter test`. Default seed is 42, sample count is 9, plus 2 warmups and a verification run. To change them, add `--dart-define=NETBUILDER_PROFILE_SEED=123` or `--dart-define=NETBUILDER_PROFILE_SAMPLES=31`. Seeds must be 0–2147483645; samples must be 3–31. The topology fixture is deterministic; timings depend on the machine and competing processes.

Look for one `NETBUILDER_OFFLINE_PROFILE` JSON line per size. Reports include device/link/address counts, synthetic JSON size in bytes, whether the tested path succeeds in the *model*, and min, median, nearest-rank p95 and max in microseconds for:

- Fixture creation and generic local plan validation (not a target's simulator acceptance check).
- End-to-end offline path reasoning and the editor's local position-snap operation.
- Plan JSON serialization plus decoding, and rendering in-memory Packet Tracer configuration text.

These numbers are diagnostic, **not** FPS, mobile or live-simulator timings; the profile does not measure paint, disk I/O, actual network throughput, Android builds, or packet delivery. The 150- and 300-device profiles do not increase any simulator/build device limit. Nine samples yield a p95 equal to the slowest sample. Use 31 samples, the same seed, and comparable machine settings for a before/after comparison. Tests verify deterministic results and report integrity, never enforce a wall-clock threshold.

Example run on Windows with Dart 3.12.0 (seed 42, nine samples, not a performance target):

| Devices | Links | Plan JSON | Generic validation median | Offline model path median |
| --- | --- | --- | --- | --- |
| 50 | 49 | 10,723 bytes | 4.16 ms | 1.55 ms |
| 150 | 149 | 31,773 bytes | 24.80 ms | 1.88 ms |
| 300 | 299 | 63,893 bytes | 59.94 ms | 2.44 ms |

The 300-device validation p95 in this single run was 199.70 ms. Recheck before treating a single slow sample as a regression.


## Production canvas frame profile

Run the separate canvas test to time the actual TopologyPreviewScreen. It opens a fresh preview, verifies that the real painter is present, presses Fit and Zoom In, then pans with a pointer gesture. Scale and translation both have to change for the test to pass.

~~~powershell
.\tool\with_flutter_lock.ps1 flutter test --no-pub --concurrency=1 --reporter=expanded --dart-define=NETBUILDER_PROFILE_REPORT=true test/offline_canvas_profile_test.dart
~~~

Look for NETBUILDER_CANVAS_PROFILE JSON lines. This uses a 1280×800 logical viewport, device pixel ratio 1, seed 42, and five samples after one warmup sequence. Set NETBUILDER_CANVAS_PROFILE_SAMPLES to 3–15 with a Dart define or reuse the optional fixture seed. Opening spans the production preview's first two widget paint frames; zoom and pan each measure the next paint frame after input dispatch. These measurements include Flutter build/layout/paint and test overhead, not GPU presentation time, native refresh rate, mobile performance, or FPS. Keep the environment settings fixed when comparing changes.

Observed Windows/Dart 3.12.0 run, milliseconds (medians):

| Devices | Open (two paint frames) | Zoom paint | Pan paint |
| --- | --- | --- | --- |
| 50 | 124.45 | 4.86 | 3.30 |
| 150 | 173.60 | 5.28 | 2.40 |
| 300 | 152.20 | 51.52 | 2.34 |

The 300-device zoom was noticeably slower during this run. It is a lead to investigate, not a threshold or performance promise.
