# Contributing

Thanks for helping. NetBuilder is safety-sensitive: a wrong plan or an
unverified autopilot step can change a real lab, so the project prefers small,
provable changes over large rewrites.

## Setup

```powershell
flutter pub get
python -m pip install --require-hashes -r sidecar/requirements.lock
python -m pip install pytest
```

`sidecar/requirements.lock` is the exact stack CI and the installer use: the
direct pins plus every transitive package, one hash per artifact. To try a
different version of something, install from `sidecar/requirements.txt`
instead.

Open the app with `flutter run -d windows`. The app starts its own engine; you
can also run `python sidecar/pt_autopilot.py` by hand when debugging the
sidecar.

### One Flutter command at a time on Windows

Two `flutter` commands running at once - a build next to a test run, or an
editor's `pub get` next to either - can both fail with
`PathAccessException: sqlite3.dll`, because the native database library is
rebuilt in place while the other process has it loaded. `tool/with_flutter_lock.ps1`
runs a command under an exclusive lock, so the second one waits instead of
crashing:

```powershell
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter test
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter build windows --release
```

Use it for anything that builds or runs the app; `flutter analyze`,
`dart format` and `flutter pub outdated` are read-only and do not need it.

## Before opening a pull request

Run all of these from the repository root unless noted:

```powershell
dart format --output=none --set-exit-if-changed .
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter analyze --fatal-infos
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter test
python -m pytest -q tool
python -m pytest -q pilot
ruff check sidecar tool pilot
python tool/check_sidecar_lock.py
cd sidecar
python -m pytest -q
```

`tool/` and `pilot/` have their own pytest suites, and `ruff` (the Python
linter, configured in `ruff.toml`) catches undefined names, redefinitions and
syntax errors across all three Python folders.

If a Windows build is blocked by a stale `sqlite3.dll`, run:

```powershell
powershell -ExecutionPolicy Bypass -File tool/clean_windows_build.ps1 -Force
```

Add or update tests with the change. UI changes need a widget test unless the
change is purely visual and is covered by an existing golden. Security-relevant
changes need a test that proves the refusal or redaction, not just a comment.

### Changing a sidecar dependency

Edit the pin in `sidecar/requirements.txt`, then regenerate the lock and
commit both together:

```powershell
uv pip compile --universal --generate-hashes --python-version 3.12 sidecar/requirements.txt -o sidecar/requirements.lock
```

`python tool/check_sidecar_lock.py` fails CI when a pin in one file disagrees
with the other.

### Coverage floors

A few files draw a security boundary - credential redaction, the engine token,
the path and XML guards, the model gateway - and each has a lowest acceptable
line coverage in `tool/coverage_floor.json`. CI checks them; to check locally:

```powershell
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter test --coverage
python tool/check_coverage_floor.py coverage/lcov.info
```

```powershell
cd sidecar
python -m coverage run --rcfile=../tool/coverage-sidecar-security.ini -m pytest -q
python -m coverage json -o ../build/sidecar-coverage.json --quiet
cd ..
python tool/check_coverage_floor.py build/sidecar-coverage.json
```

Raise a floor when coverage goes up. Never lower one to get a build green.

## Pull request shape

- **One extraction per PR.** Moving a widget, a service or a sidecar subsystem
  out of a monolith should not also change behavior. Keep the old public
  behavior and widget keys; let tests prove the move.
- **One dependency major per PR.** `file_picker`, `flutter_secure_storage`,
  `share_plus` and similar upgrades are separate from feature work and include
  a platform smoke test.
- **No behavior changes hidden in formatting.** Mechanical formatting is its
  own commit or PR.
- **Security boundaries do not widen casually.** The engine stays on
  `127.0.0.1`; provider keys never leave the loopback engine; release
  cleartext stays disabled; diagnostics stay redacted.
- **Version source stays `package_info_plus`.** Do not add a second hard-coded
  release number.

A PR description should say what changed, what did not change, which commands
were run, and which platforms were exercised.

## Code style

- `dart format` is the formatter; `flutter analyze --fatal-infos` is the gate.
- Prefer a small widget with data and callbacks over reaching back into a
  screen's state. The composer and chat presence widgets are the pattern.
- Keep comments about *why*, especially where a safety rule or an estimation
  choice is not obvious.
- Never log API keys, passwords, raw configurations or full provider
  responses. Use `CredentialRedaction` before writing error text.
- Do not add secrets to fixtures. Use obviously fake values.

## Tests and CI

CI runs on Linux and Windows, plus a debug APK on pull requests and a signed
APK for `v*` tags. Every GitHub Action is pinned to a commit SHA (Dependabot
keeps them current, see `.github/dependabot.yml`), OSV-Scanner checks the Dart
and Python dependencies on every push, and the sidecar job installs from
`sidecar/requirements.lock` so CI tests the stack the installer ships.

The tag job requires these repository secrets:

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Without them a tagged release fails on purpose; a release must not silently
ship with the debug key. Local builds without `android/key.properties` still
use the debug signing config.

A few tests skip themselves when their environment is absent rather than
failing: `pkt_viewer_test.dart` on non-Windows, `build_from_real_lab_test.dart`
without the sample-lab folder, and the sidecar/launcher checks without Python
or a launcher on `PATH`. A skip is not a pass - rerun those where the fixture
exists before claiming the workflow works.

## Reporting security issues

Do not open a public issue with a key, password or a reproducible credential
leak. Follow [SECURITY.md](SECURITY.md).
