# NetBuilder AI

A local-first network builder: describe a lab in plain language and the app
turns it into a validated plan, compiles it into a real Packet Tracer `.pkt`
offline, and can drive Packet Tracer or talk to GNS3 to build and verify the
topology step by step.

It works with **no API key at all** - planning, the offline assistant, subnet
math and `.pkt` compilation all run locally. A Gemini key is optional and only
adds model-written chat answers on top.

## Quickstart

Requirements: Flutter 3.44 (Dart ^3.12). The Packet Tracer autopilot and the
local engine need Windows and Python 3.12; see the
[supported configuration matrix](docs/supported-configurations.md).

```powershell
flutter pub get
flutter run -d windows
```

To run the local engine by hand instead of letting the app start it:

```powershell
pip install -r sidecar/requirements.txt
python sidecar/pt_autopilot.py
```

The app normally starts and stops its own engine and shows its state in the
top bar. The Windows installer scripts live in `packaging/`.

To build and verify the Windows tester package:

```powershell
powershell -ExecutionPolicy Bypass -File packaging\build_installer.ps1
powershell -ExecutionPolicy Bypass -File packaging\verify_release.ps1
powershell -ExecutionPolicy Bypass -File packaging\test_install.ps1
```

See [packaging/README.md](packaging/README.md) for signing, the portable ZIP,
the clean-VM checklist and the upgrade test.

### Optional: a model key

Settings > model key. Keys are stored in the OS secure storage, never in logs
or diagnostics. Without a key the app stays fully usable: chat falls back to
the offline assistant and says so.

### Optional: the model gateway

The engine's model calls - the stuck-step repair and the AI-suggest passes -
go through the open-source
[Respan Gateway](https://github.com/respanai/respan-gateway)
running in-process in the local engine. The provider chosen in Settings (Gemini,
or any OpenAI-compatible endpoint) is configured in the gateway, and the engine
sends it one OpenAI chat request, so a repair call costs the same provider key
and nothing else. No Respan account, hosted credits or tracing export are
involved.

`respan-gateway` ships in `sidecar/requirements.txt`, so
`pip install -r sidecar/requirements.txt` is all it needs. To see which route
the engine would take:

```powershell
Invoke-RestMethod http://127.0.0.1:5005/llm_status
# transport = "gateway" (in-process) or "direct" (no wheel, or a provider
# that needs extra headers, which keeps the older direct request)
```

Without the wheel the repair loop keeps working on its own direct request.
The engine tests cover both routes: `cd sidecar; python -m pytest
test_model_gateway.py -q`.

Observed on a loopback OpenAI-compatible fixture standing in for the provider:
a stuck-step repair ran engine -> gateway -> provider, which received
`model=fixture-model` and the 522-character redacted prompt, and the reply
parsed into `interface g0/2`, `description to-HQ_Switch`. That check made no
live provider request; a real keyed run is the normal
`flutter run -d windows` flow.

## What you can do

- **Plan in a sentence.** "2 routers, 2 switches and 50 PCs with OSPF" becomes
  a validated plan you can explain, edit and build.
- **Build offline.** "Build the .pkt" writes a real file with no Packet
  Tracer window, then reads it back and reports whether it matches the plan.
- **Use the optional autopilot.** With Packet Tracer installed, the local
  Python sidecar drives the window and verifies each step on screen. It is
  fail-closed: a step it cannot prove is reported, never assumed.
- **Keep the knowledge.** Rules, phrasings, preferences and repair history
  live in a local database you can review, teach and forget.
- **Choose a target.** GNS3, Packet Tracer, Cisco IOS config export and AWS VPC / Terraform export. Direct Cisco device deployment over SSH is not supported.
- **Get advice.** Ask design questions ("how many access points for 50
  users?") and get a recommendation with trade-offs, not just a build.

## Documentation

- [Network studio](docs/network-studio.md) covers department expansion, wireless planning, access rules, terminals, guided diagnosis and PDF reports.

- [Architecture](docs/architecture.md) - how the app, engine and memory fit
  together, and where the security boundaries are.
- [Troubleshooting](docs/troubleshooting.md) - engine, startup, database and
  autopilot failures, plus where the local logs are.
- [Memory, context and verification](docs/memory-and-verification.md) - what
  the app remembers, how the runtime window limits a model, and what each
  level of "verified" means.
- [Supported configurations](docs/supported-configurations.md) - platforms,
  providers and what is deliberately unsupported.
- [Packaging and clean-VM check](packaging/README.md) - signed installer,
  portable ZIP, manifests, install/upgrade tests and uninstall behavior.
- [Pilot kit](pilot/README.md) - scripted tasks, metrics definitions and the
  local scorecard summarizer.
- [Dependency notes](docs/dependencies.md) - upgrade status, the staged
  secure-storage migration and the coupled `win32` 6 stack.
- [Offline topology performance profile](docs/offline-topology-profile.md) - seeded timing diagnostics for 50, 150 and 300 devices.
- [Contributing](CONTRIBUTING.md) - setup, test commands and PR rules.
- [Security](SECURITY.md) - reporting and privacy guarantees.
- [Changelog](CHANGELOG.md) - what changed.

## Privacy

- Memories, transcripts and rules stay in the local SQLite store.
- API keys stay in OS secure storage. The local engine receives provider
  settings only over loopback and keeps the key in memory. A remote engine is
  refused so a key cannot be shipped to another host.
- Diagnostics are local-only and redacted; exporting them is a deliberate
  action, and screenshots are opt-in.
- Phones build `.pkt` files on-device. Remote engine control is experimental
  and unsupported.

What leaves the device, and when:

- Typed messages and plans stay on-device by default. If you configure a
  remote AI provider, it receives the messages and plan context used for
  its answers under that provider's terms.
- **Web lookup** can send an approved search query to the lookup service.
  Automatic lookup requires a separate opt-in. Local AI and Offline modes
  block it.
- **Report chat** only sends the editable preview you explicitly confirm.
  Start with only an issue category if you do not want to send chat text.
  NetBuilder administrators can view a report for up to 30 days. To ask
  for earlier deletion, contact Support with its reference. The app
  does not send files, device logs, or unrelated conversations.
- **Voice input (the microphone button)** hands your audio to the operating
  system's speech recognizer. Depending on the device and its language
  settings that recognizer may be an online service run by the OS vendor
  (for example Google or Microsoft speech services). NetBuilder does not
  upload audio itself and keeps no recording; if that matters on your
  network, leave the microphone button unused and type. Voice output uses the
  voices installed on the device and is local.
- **The update check** makes one plain request to
  `https://netbuilder.vercel.app/api/updates` (cached for 12 hours). It sends
  no message content, plan, key or identifier - only what any HTTPS request
  carries (IP address and standard request headers).

## License

MIT - see [LICENSE](LICENSE).
