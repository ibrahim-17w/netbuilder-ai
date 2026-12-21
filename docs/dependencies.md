# Dependency upgrade notes

Dependency majors are separate from feature work and from each other where
the resolver allows it. This file records the ones that cannot move alone, so
the next PR does not rediscover the constraint from a failing `pub get`.

## Done

| Package | From | To | Verification |
| --- | --- | --- | --- |
| `cupertino_icons` | 1.x | 2.x | analyze, widget/chat tests, Android debug APK |
| `pillow` (sidecar) | 12.3.0 | 13.0.0 | `pip-audit` clean: 12.3.0 carried 42 advisories, all fixed in 13.0.0; sidecar OCR, screenshot and PKT-audit tests pass on the new pin. The 7 pre-existing sidecar test failures listed below are unrelated |
| `flutter_secure_storage` | 9.x | 10.3.1 | analyze, settings/secret tests, Windows release smoke, Android debug APK |

The secure-storage move is deliberately staged. Version 11 cannot read the
EncryptedSharedPreferences data written by version 9; its changelog requires a
version 10 first run so the custom-cipher migration can happen. Version 10.3.1
still supports the current Windows plugin (`win32` 5), so it can ship on its
own. The deprecated `encryptedSharedPreferences` selector was removed so the
first access performs that migration.

## Within-constraint updates (2026-12-20)

`flutter pub upgrade` moves every package that already satisfies the declared
constraints. On Flutter 3.44.0 / Dart 3.12 it changed 26 entries in
`pubspec.lock`, none of them a major:

| Group | From -> To |
| --- | --- |
| `sqflite`, `sqflite_android`, `sqflite_common_ffi` | 2.4.3 -> 2.4.8 (`sqflite_common` 2.5.11 -> 2.5.19) |
| `shared_preferences` (+ android, foundation) | 2.5.5 -> 2.5.6 (android 2.4.28 -> 2.5.5) |
| `file_picker` (+ darwin, web) | 13.6.1 -> 13.6.3 |
| `http` | 1.6.0 -> 1.7.0 |
| `jni`, `jni_flutter` | 1.0.3 -> 1.3.0 / 1.1.1 |
| `uuid`, `provider`, `crypto`, `platform`, `url_launcher_windows` | 4.6.0 -> 4.7.0, 6.1.5+1 -> 6.1.6, 3.0.7 -> 3.0.8, 3.1.6 -> 3.2.0, 3.1.6 -> 3.1.7 |

Verified with the full `flutter test` suite, a Windows release build with the
startup smoke test, and an Android debug APK build.

What did NOT move. `flutter pub outdated` reports these as newer but not
resolvable on Flutter 3.44.0 / Dart 3.12.0, and none of them is a direct
dependency of the app, so there is no constraint of ours to relax:

- **Pinned exactly by the Flutter SDK's own pubspecs** (checked in
  `flutter/packages/`): `meta` 1.18.0 and `vector_math` 2.2.0 and
  `material_color_utilities` 0.13.0 by `flutter`; `test_api` 0.7.11,
  `matcher` 0.12.19, `stack_trace` 1.12.1 and `clock` 1.1.2 by
  `flutter_test`; `intl` 0.20.2 by `flutter_localizations`. These move with
  the SDK, never with this app.
- **Need a newer Dart** (from each version's `environment.sdk` on pub.dev):
  `xml` 7.2.0 and `petitparser` 7.3.0 require Dart `^3.14.0`.
- **Held by another package's constraint or by the tool**: `cross_file`
  0.4.1 (the `file_picker` family pins the 0.3.x line), `objective_c` 9.6.4
  (`path_provider_foundation`), and the native-assets chain
  `sqlite3` 3.9.3 / `hooks` 2.2.0 / `code_assets` 2.2.0 /
  `native_toolchain_c` 0.19.7 / `record_use` 1.1.1, which the resolver will
  not move on this SDK.

`flutter pub outdated` still lists 24 packages with newer incompatible
versions after this upgrade; all fall in the groups above.

## Coordinated Windows dependency migration: applied

The current checkout already uses the four coordinated majors:
`file_picker` 13, `share_plus` 13, `package_info_plus` 10 and
`flutter_secure_storage` 11. The resolved Windows stack uses `win32` 6.
These are not pending upgrades. See `pubspec.lock` for exact versions.

The group moved together because earlier plugin majors required incompatible
`win32` versions. Do not force an incompatible mix with dependency overrides.
Native file picking, saving and secure-storage migration still deserve manual
platform checks when preparing a release; a passing Dart test does not prove
that a Windows dialog or an upgrade from an older installed app works.

For users still on secure-storage v9, preserve the two-stage upgrade path:
open a v10-based app first so its migration can run before switching to v11.
This checkout's dependency versions do not establish which releases users
actually installed or whether they completed that migration.

## Sidecar pins

`sidecar/requirements.txt` names the direct pins, and `sidecar/requirements.lock`
freezes the whole stack: every direct pin, every transitive package, and one
hash per artifact. CI and `packaging/build_installer.ps1` both install from
the lock with `pip install --require-hashes`, so two runs cannot quietly
resolve different stacks. The `sidecar` job also runs
`pip-audit -r sidecar/requirements.txt`, which fails the build when an
advisory has a fixed version.

After changing a pin, regenerate the lock and commit both together:

```
uv pip compile --universal --generate-hashes --python-version 3.12 sidecar/requirements.txt -o sidecar/requirements.lock
```

`python tool/check_sidecar_lock.py` fails when a pin in one file disagrees
with the other. The lock was proven by installing it with `--require-hashes`
into an empty virtualenv and running the full suite there.

`ruff.toml` holds the Python lint rule set (undefined names, redefinitions,
syntax errors, a few error-class rules). It is clean, and `ruff check sidecar
tool pilot` runs in CI; widen it one rule at a time, only with a rule that is
clean the day it is added.

## Sidecar suite status

The suite is green: `746 passed, 2 skipped` on Windows with the locked stack,
on Python 3.12 - the version the CI sidecar jobs use. Run it from a virtualenv
installed from the lock:

```
python -m pip install --require-hashes -r sidecar/requirements.lock
python -m pip install pytest
python -m pytest -q sidecar
```

`tool/` and `pilot/` have their own suites (`python -m pytest -q tool`,
`python -m pytest -q pilot`), and CI runs all three.

### Security-boundary coverage

The modules that handle a credential, a path or an XML element are measured
on every sidecar run, and `tool/coverage_floor.json` sets the minimum percentage of
lines each module's tests must cover:

| Module | Measured | Floor |
| --- | --- | --- |
| `sidecar/path_guard.py` | 100% | 95% |
| `sidecar/xml_guard.py` | 100% | 95% |
| `sidecar/redaction.py` | 100% | 95% |
| `sidecar/model_gateway.py` | 100% | 95% |

`model_gateway.py` is where the provider key is handled, and it had no tests
at all until 2026-12-20 (29% from incidental imports). `test_model_gateway.py`
pins that the key reaches the provider config and nothing else, that a
user-set base URL must be an http(s) origin, that a gateway built for one key
is closed and never reused for another, and that privacy mode's `reset`
drops the gateway that held the key.

The seven failures this file used to list were stale test expectations, not
product defects, and they are fixed:

- `test_device_palette.py` (3 tests) still treated `bridge` as unsupported
  after it graduated to `OFFLINE_ONLY_DEVICE_KINDS` on 2026-11-14, when a
  harvested `Bridge-PT` template made the offline build work. The offline
  compile map gained `"bridge": "Bridge-PT"`, and the "no substitute" cases
  moved to `repeater`, which is the kind that is still unsupported. The
  overwrite-guard failure was the dirty-tree case, now prevented by the
  per-test `NETBUILDER_PKT_DIR` in `conftest.py`.
- `test_pkt_ap_cabling.py` asserted `FastEthernet0` for the AP end of the
  cable. Packet Tracer labels a repeater module's pins `Port N`, and naming
  them after an interface family is what made PT reject the file; the test now
  asserts the switch end and the AP end separately. Its port scan anchored on
  `<PORT><TYPE>`, which no real block matches because ACL fields come first.
- `test_pkt_generator.py::test_harvest_adds_models_without_losing_existing_ones`
  harvested one source while asserting two were scanned. It now harvests both
  saves, which makes "an existing model survives" a real dedup check.
- `test_reported_fixes.py` (2 tests) patched `urllib.request.urlopen`, but
  `_llm_request` goes through `model_gateway` first, so the mock was never
  reached and the test opened a real socket. They force the documented direct
  fallback (`_llm_gateway_ready` -> False) before patching urlopen.
