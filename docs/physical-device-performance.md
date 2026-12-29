# Local phone performance gate
These are engineering targets for a physical Android device, not measured results. See native-acceptance-2026-12-23.md for the distinct Windows file benchmark. Its results do not verify Android performance or native Packet Tracer compatibility.

Use the same 317-device campus fixture on an older 6 GB, 60 Hz Android phone for both baseline and candidate. Record Android API, build, profile/release mode, and device class locally. For 1,000 devices, reuse the same exact fixture and inventory checks across each comparison. Use a profile build for frame timings and repeat separately with the release candidate for actual user-visible latency and PSS. No online account, live router or user file is required.

| Metric | 317 devices | 1,000 devices |
| --- | ---: | ---: |
| Pan frame time, p95 | 32 ms | 46 ms |
| Zoom frame time, p95 | 32 ms | 46 ms |
| Exact device-search response, p95 | 180 ms | 300 ms |
| .pkt export including local readback, p95 | 12 s | 35 s |
| Peak total app PSS | 450 MiB | 600 MiB |

1. Warm up by opening the fixture, panning, zooming, searching, and exporting once. Confirm the saved device and cable counts on reopen.
2. Capture two seconds of horizontal panning and a separate zoom gesture with Flutter DevTools Performance. Record 20–100 consecutive frame durations per workload, in milliseconds. Do not cherry-pick. A 32 ms frame is roughly two 60 Hz intervals, not a promise of 60 FPS.
3. Time 20 searches from submit to the resulting device, and 20 exports from start to the file-readback result. Reuse the same device names. Record timeouts separately; successful trials alone cannot qualify a failing run.
4. On a one-device USB connection, collect TOTAL PSS from adb shell dumpsys meminfo com.netbuilder.net_builder. Divide KiB by 1024 to obtain MiB; take at least 20 samples across the workloads. Do not share raw captures or device identifiers by default.
5. Pass the measured numeric arrays to the existing local PowerShell script, with the new -ComparePhysicalBudgets switch.

    .\tool\summarize_android_benchmark.ps1 -DeviceKind physical -AndroidApi $api -AppBuild $build -DeviceCount 317 -PanMs $pan -ZoomMs $zoom -SearchMs $search -ExportMs $export -PssMiB $pss -ComparePhysicalBudgets

The script prints JSON locally and marks emulators, unsupported fixture sizes and insufficient samples unverified. A numeric result does not verify device provenance or native simulator behavior.
