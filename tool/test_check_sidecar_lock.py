"""The sidecar lock check: direct pins in, agreement or a named mismatch out."""
from __future__ import annotations

import importlib.util
import sys
from pathlib import Path

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "check_sidecar_lock", _here / "check_sidecar_lock.py")
check = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = check
_spec.loader.exec_module(check)


def _write(path: Path, text: str) -> Path:
    path.write_text(text, encoding="utf-8")
    return path


def test_the_committed_lock_matches_the_committed_pins():
    """The pair in the tree is the one CI and the installer install from."""
    assert check.main([]) == 0


def test_a_bumped_pin_that_never_reached_the_lock_is_named(tmp_path, capsys):
    requirements = _write(tmp_path / "requirements.txt",
                          "pillow==13.0.0\npyautogui==0.9.54\n")
    lock = _write(tmp_path / "requirements.lock",
                  "pillow==12.0.0 \\\n    --hash=sha256:abc\n"
                  "pyautogui==0.9.54 \\\n    --hash=sha256:def\n"
                  "    # via\n    #   -r in.txt\n")

    assert check.main(["--requirements", str(requirements),
                       "--lock", str(lock)]) == 1
    out = capsys.readouterr().out
    assert "pillow: requirements.txt says 13.0.0, lock says 12.0.0" in out
    assert "pyautogui" not in out


def test_a_pin_missing_from_the_lock_is_reported(tmp_path):
    requirements = _write(tmp_path / "requirements.txt", "pynput==1.8.2\n")
    lock = _write(tmp_path / "requirements.lock", "six==1.17.0\n")

    assert check.main(["--requirements", str(requirements),
                       "--lock", str(lock)]) == 1


def test_markers_and_hashes_do_not_leak_into_versions(tmp_path):
    requirements = _write(tmp_path / "requirements.txt", "pywin32==312\n")
    lock = _write(tmp_path / "requirements.lock",
                  "pywin32==312 ; sys_platform == 'win32' \\\n"
                  "    --hash=sha256:abc\n")

    assert check.main(["--requirements", str(requirements),
                       "--lock", str(lock)]) == 0


def test_package_names_compare_in_canonical_form(tmp_path):
    requirements = _write(tmp_path / "requirements.txt",
                          "PyYAML==6.0\npython_dateutil==2.9.0\n")
    lock = _write(tmp_path / "requirements.lock",
                  "pyyaml==6.0\npython-dateutil==2.9.0\n")

    assert check.direct_pins(requirements) == {
        "pyyaml": "6.0", "python-dateutil": "2.9.0"}
    assert check.mismatches(
        check.direct_pins(requirements), check.lock_pins(lock)) == []


def test_an_unreadable_or_empty_pin_file_is_a_usage_error(tmp_path, capsys):
    assert check.main(["--requirements", str(tmp_path / "missing.txt")]) == 2
    assert "cannot read" in capsys.readouterr().err

    blank = _write(tmp_path / "requirements.txt", "# nothing pinned yet\n")
    lock = _write(tmp_path / "requirements.lock", "")
    assert check.main(["--requirements", str(blank), "--lock", str(lock)]) == 2
    assert "names no pin" in capsys.readouterr().err
