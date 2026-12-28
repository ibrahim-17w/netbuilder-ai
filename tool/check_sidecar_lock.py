#!/usr/bin/env python3
"""Fail when sidecar/requirements.lock no longer matches requirements.txt.

The lock is generated (the header of sidecar/requirements.txt carries the
command), so CI does not resolve anything here. It checks the one mistake a
generated file invites: a pin bumped in requirements.txt without regenerating
the lock, which would let CI test one stack while the installer freezes
another. Every direct pin has to appear in the lock at the same version.

Transitive drift is out of scope: only re-running ``uv pip compile`` can show
it. A lock that was hand-edited to copy a new version is still caught, at
install time, by the artifact hashes it did not copy.

Usage:
    python tool/check_sidecar_lock.py
    python tool/check_sidecar_lock.py --requirements X.txt --lock Y.lock

Exit codes: 0 when the lock matches, 1 on a mismatch, 2 when a file cannot
be read or names no pin at all.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# requirements.txt pins a line at a time; the lock ends a pin with a space,
# then either a marker (``; sys_platform == 'win32'``) or the continuation
# backslash of its hash list. Neither belongs to the version.
DIRECT_PIN = re.compile(r"^\s*([A-Za-z0-9][A-Za-z0-9._-]*)==([^\s#;\\]+)")
LOCK_PIN = re.compile(r"^([A-Za-z0-9][A-Za-z0-9._-]*)==([^\s;\\]+)")


def canonical(name: str) -> str:
    """PEP 503 form, so ``PyYAML`` and ``pyyaml``, ``python_dateutil`` and
    ``python-dateutil`` are one name (the lock lower-cases and re-hyphenates).
    """
    return re.sub(r"[-_.]+", "-", name).lower()


def _pins(path: Path, pattern: re.Pattern[str]) -> dict[str, str]:
    pins: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        match = pattern.match(line)
        if match:
            pins[canonical(match.group(1))] = match.group(2)
    return pins


def direct_pins(path: Path) -> dict[str, str]:
    """The hand-written pins in a requirements file."""
    return _pins(path, DIRECT_PIN)


def lock_pins(path: Path) -> dict[str, str]:
    """Every pin in a generated lock, transitive packages included."""
    return _pins(path, LOCK_PIN)


def mismatches(required: dict[str, str], locked: dict[str, str]) -> list[str]:
    """One human-readable line per direct pin the lock disagrees with."""
    problems = []
    for name, version in sorted(required.items()):
        if name not in locked:
            problems.append(f"{name}=={version} is pinned but absent from the lock")
        elif locked[name] != version:
            problems.append(
                f"{name}: requirements.txt says {version}, lock says {locked[name]}")
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--requirements", type=Path,
        default=ROOT / "sidecar" / "requirements.txt",
        help="the hand-written direct pins (default: sidecar/requirements.txt)")
    parser.add_argument(
        "--lock", type=Path,
        default=ROOT / "sidecar" / "requirements.lock",
        help="the generated lock (default: sidecar/requirements.lock)")
    args = parser.parse_args(argv)

    try:
        required = direct_pins(args.requirements)
        locked = lock_pins(args.lock)
    except (OSError, UnicodeDecodeError) as exc:
        print(f"error: cannot read a pin file: {exc}", file=sys.stderr)
        return 2
    if not required:
        print(f"error: {args.requirements} names no pin", file=sys.stderr)
        return 2

    problems = mismatches(required, locked)
    if problems:
        print("requirements.lock does not match requirements.txt. Regenerate it "
              "with the command in the header of sidecar/requirements.txt:")
        for line in problems:
            print(f"  {line}")
        return 1
    print(f"requirements.lock matches all {len(required)} direct pins "
          f"({len(locked)} packages locked)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
