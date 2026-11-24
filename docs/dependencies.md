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

## Blocked on a coordinated `win32` 6 stack

The following cannot resolve independently on the current SDK:

| Package | Target | Why it cannot move alone |
| --- | --- | --- |
| `file_picker` | 13.x | 13 uses `windows_file_picker` 2, which requires `win32` 6 |
| `share_plus` | 13.x | 13 requires `win32` 6; 12 requires `win32` 5 |
| `package_info_plus` | 10.x | 9 requires `win32` 5; 10 requires `win32` 6 |
| `flutter_secure_storage` | 11.x | 11 requires the Windows plugin 4.2.x (`win32` 6) and removes the v9 backend |

A `file_picker` 13 upgrade alone fails because `share_plus` 12 pins `win32` 5.
Adding `share_plus` 13 then fails because `package_info_plus` 9 pins `win32` 5.
Keeping secure storage 10 also pins `win32` 5. There is no honest single-package
order that resolves; the group has to move together.

### Verified resolvable on Flutter 3.44 / Dart 3.12 (2026-11-24)

Moving all four in one `flutter pub get` **does** resolve - `win32` 5.15.0 ->
6.4.0, `windows_file_picker` 2.0.2 added, 18 dependencies changed, no
`dependency_overrides`. The resolver is settled; the code migration is the
work:

- `FilePicker.platform` no longer exists; the API is top-level
  (`FilePicker.pickFiles(...)`). 16 call sites: `chat_screen`, `import_screen`,
  `memory_screen`, `pkt_files_screen`, `project_package_actions`,
  `settings_screen`, `capability_registry`, `pkt_export_service`.
- `pickFiles` returns `List<PlatformFile>` directly, so the `.files` unwrap
  goes away, and `allowMultiple` is gone: single vs multi is which method you
  call.
- `withData` is gone; read through `PlatformFile.readAsBytes()`.
- `saveFile` requires `bytes` and returns a `Uri`, so all 4 callers that treated
  the result as a filesystem path have to change.

That is the same 20-call-site surface the safe order below already asks for,
which is why it is a dependency-only PR. The native dialogs cannot be exercised
by `flutter test`, so it still lands with the Windows release, Android debug and
packaged-launch smoke tests.

### Safe order

1. Ship the v10 secure-storage build and let users open it at least once. That
   performs the key migration while the old backend is still readable.
2. In one dedicated dependency PR (no feature work), move
   `flutter_secure_storage` to 11, `file_picker` to 13, `share_plus` to 13 and
   `package_info_plus` to 10. Record why the four are one PR in the description.
3. Migrate the file-picker call sites: `FilePicker.pickFile()` is now the
   single-file API, `pickFiles()` always returns a list, `PlatformFile.bytes`
   is gone (`readAsBytes()`), and `saveFile()` takes bytes and returns a URI.
4. Smoke-test Windows release, Android debug and the packaged Windows launch.

Do not use `dependency_overrides` to force `win32` 6 under the old plugins.
They compile against the 5.x API and can fail at runtime, which is worse than
staying one major behind.

## Sidecar pins

`sidecar/requirements.txt` is the stack the PyInstaller bundle ships, so the
`sidecar` CI jobs install from that file
(`pip install -r sidecar/requirements.txt pytest`) instead of from unpinned
package names. The ubuntu job also runs
`pip-audit -r sidecar/requirements.txt`, which fails the build when an
advisory has a fixed version.

## Sidecar suite status

The suite is green: `635 passed, 1 skipped` on Windows with the pinned stack.
Run it from a 3.12 virtualenv, matching the Python the CI sidecar jobs use
(`uv venv --python 3.12 .venv`, then
`uv pip install -r sidecar/requirements.txt pytest`).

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
