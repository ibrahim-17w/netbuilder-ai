#!/usr/bin/env python3
"""Hold a line-coverage floor for the files that draw a security boundary.

Coverage across the whole app is not a useful number here: a corpus file or a
widget can be tested thinly without anyone being worse off. What must not go
untested is the code that redacts a credential, decides which engine may hold
a key, or refuses a path or an XML element, because an uncovered branch there
is a way for a secret or a file to slip through. tool/coverage_floor.json
lists those files with the lowest share of lines each may have hit.

Two reports are accepted, so one script serves both languages:

* an lcov file, from ``flutter test --coverage`` (Dart);
* coverage.py's JSON, from ``coverage json`` (Python).

A listed file is checked against a report that covers its language, and it
fails the run when it is below its floor or missing from that report: a floor
that silently stops measuring is worse than a low number. A listed file that
no longer exists in the tree fails too, so a rename cannot leave a floor
pointing at nothing.

Usage:
    python tool/check_coverage_floor.py coverage/lcov.info
    python tool/check_coverage_floor.py build/sidecar-coverage.json

Exit codes: 0 when every listed file is at or above its floor, 1 when one is
below it or absent, 2 when the report or the floor file cannot be read.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_FLOOR = ROOT / "tool" / "coverage_floor.json"


def parse_lcov(text: str) -> dict[str, tuple[int, int]]:
    """Map each source path in an lcov report to (lines hit, lines found)."""
    measured: dict[str, tuple[int, int]] = {}
    path: str | None = None
    hit = total = 0
    line_hit = line_total = 0
    for line in text.splitlines():
        if line.startswith("SF:"):
            path, hit, total, line_hit, line_total = line[3:].strip(), 0, 0, 0, 0
        elif line.startswith("LF:") and path is not None:
            total = int(line[3:])
        elif line.startswith("LH:") and path is not None:
            hit = int(line[3:])
        elif line.startswith("DA:") and path is not None:
            # A writer that omits the LF/LH totals still lists every line.
            line_total += 1
            line_hit += int(line[3:].split(",")[1]) > 0
        elif line == "end_of_record" and path is not None:
            measured[_relative(path)] = (
                (hit, total) if total else (line_hit, line_total))
            path = None
    return measured


def parse_coverage_json(data: dict) -> dict[str, tuple[int, int]]:
    """The same shape from coverage.py's JSON export."""
    measured: dict[str, tuple[int, int]] = {}
    for path, entry in data.get("files", {}).items():
        summary = entry.get("summary", {})
        measured[_relative(path)] = (
            int(summary.get("covered_lines", 0)),
            int(summary.get("num_statements", 0)),
        )
    return measured


def _relative(path: str) -> str:
    """A repo-relative path with forward slashes, the form the floor uses."""
    normalized = path.strip().replace("\\", "/")
    if normalized.startswith(str(ROOT).replace("\\", "/") + "/"):
        normalized = normalized[len(str(ROOT)) + 1:]
    return normalized.removeprefix("./")


def load_report(path: Path) -> dict[str, tuple[int, int]]:
    text = path.read_text(encoding="utf-8")
    if text.lstrip().startswith("{"):
        return parse_coverage_json(json.loads(text))
    return parse_lcov(text)


def percent(hit: int, total: int) -> float:
    """Hit share; a file with nothing to measure counts as covered."""
    return 100.0 if total == 0 else 100.0 * hit / total


def _language(path: str) -> str:
    return Path(path).suffix


def _resolve(path: str, report: dict[str, tuple[int, int]]) -> str | None:
    """The report key that measures [path], wherever the report was made.

    coverage.py writes each path relative to the directory it ran in: the
    sidecar suite is run from ``sidecar/``, so its JSON says
    ``model_gateway.py`` while the floor says ``sidecar/model_gateway.py``.
    On Windows the same report can also carry an absolute path whose drive
    letter differs in case from this checkout's. A floor path and a report
    key name the same file when one is the tail of the other.

    A tail match is trusted only when it is unique. Two files with one name
    in two folders cannot be told apart from a bare name, and guessing would
    let one file's coverage vouch for another.
    """
    if path in report:
        return path
    wanted = path.replace("\\", "/")
    hits = []
    for key in report:
        candidate = key.replace("\\", "/")
        if (candidate.lower().endswith("/" + wanted.lower())
                or wanted.lower().endswith("/" + candidate.lower())):
            hits.append(key)
    return hits[0] if len(hits) == 1 else None


def review(report: dict[str, tuple[int, int]], floor: dict[str, float],
           root: Path = ROOT) -> list[tuple[str, str, str]]:
    """One row per floor entry: (path, verdict, detail).

    Verdicts: ``below``, ``absent`` (the report covers this language but not
    this file), ``stale`` (the file is gone from the tree) and ``ok``. Entries
    in a language the report does not cover are not rows at all.
    """
    languages = {_language(path) for path in report}
    rows: list[tuple[str, str, str]] = []
    for path, minimum in sorted(floor.items()):
        if _language(path) not in languages:
            continue
        if not (root / path).is_file():
            rows.append((path, "stale", "file no longer exists; re-point or drop the entry"))
            continue
        measured = _resolve(path, report)
        if measured is None:
            rows.append((path, "absent", f"not in the report (floor {minimum:g}%)"))
            continue
        hit, total = report[measured]
        share = percent(hit, total)
        if share + 1e-9 < minimum:
            rows.append((path, "below", f"{hit}/{total} lines = {share:.1f}% (floor {minimum:g}%)"))
        else:
            rows.append((path, "ok", f"{hit}/{total} lines = {share:.1f}%"))
    return rows


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("report", type=Path,
                        help="an lcov .info file or a coverage.py JSON export")
    parser.add_argument("--floor", type=Path, default=DEFAULT_FLOOR,
                        help="the floors (default: tool/coverage_floor.json)")
    args = parser.parse_args(argv)

    try:
        report = load_report(args.report)
        floor = json.loads(args.floor.read_text(encoding="utf-8"))
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(f"error: cannot read the report or the floor: {exc}", file=sys.stderr)
        return 2
    if not floor:
        print(f"error: {args.floor} lists no file", file=sys.stderr)
        return 2

    rows = review(report, floor)
    if not rows:
        print("error: the report covers none of the floor's languages", file=sys.stderr)
        return 2
    failed = 0
    for path, verdict, detail in rows:
        if verdict == "ok":
            print(f"  ok      {path}: {detail}")
        else:
            failed += 1
            print(f"  {verdict:<7} {path}: {detail}")
    if failed:
        print(f"{failed} of {len(rows)} security-boundary files are under "
              "their coverage floor (tool/coverage_floor.json).")
        return 1
    print(f"All {len(rows)} security-boundary files are at or above their floor.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
