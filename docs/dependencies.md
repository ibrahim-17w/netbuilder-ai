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

## Known sidecar test failures (not dependency-related)

These fail identically on `pillow` 12.3.0 and 13.0.0, so the pin bump did not
cause them and is not blocked on them. They are listed so the next run does
not treat them as upgrade regressions:

- `test_device_palette.py` (3 tests): a planner kind that should be reported
  as `unsupported` comes back as `offline_only`, the offline palette has no
  `bridge` entry, and the "rejects an unsupported kind" case trips
  `pkt_builder`'s overwrite guard because the gitignored `sidecar/pkt_output/`
  already holds a local `unsupported.pkt`; that last one only fails on a dirty
  working tree, not in CI.
- `test_pkt_ap_cabling.py`: the generated LINK block references
  `FastEthernet0/1` and `Port 0` instead of the AP's Ethernet port.
- `test_pkt_generator.py::test_harvest_adds_models_without_losing_existing_ones`:
  the harvest scans 1 source where the test expects 2.
- `test_reported_fixes.py` (2 tests): the mocked model endpoint answers
  `HTTP 502` / `HTTP 400`, so the gateway error path runs instead of the
  mocked response.
