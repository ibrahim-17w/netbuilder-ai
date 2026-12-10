#!/usr/bin/env python3
"""Turn a training export into misparse regression fixtures.

The app export (Memory > Export training data, or the chat header export)
carries a `findings` worklist: every misparse the user had to correct, with
the wording they typed, what the app understood, and what they meant.
Those rows are the best paraphrase corpus there is - real wording, real
corrections - but by hand they never become tests.

This tool mines one export into `test/fixtures/misparse_findings.json`
(deduped, repeat offenders first) and prints a summary: by slot, the worst
repeat offenders, and the unanswered questions (corpus gaps a human should
turn into topics). The matching Dart gate,
test/misparse_findings_regression_test.dart, then pins two invariants per
case: the corrected brief still parses to a real plan, and the original
wording still misparses (a case that starts passing here is stale - the
app learned it, so promote it to a permanent test and drop the row).

Usage:
    python tool/findings_to_fixtures.py path/to/export.json
    python tool/findings_to_fixtures.py path/to/export.json --out OUT.json

Nothing here touches the app; the export is read-only input.
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = REPO_ROOT / "test" / "fixtures" / "misparse_findings.json"


def _walk(node):
    """Yield every dict in a decoded JSON tree, depth-first."""
    if isinstance(node, dict):
        yield node
        for value in node.values():
            yield from _walk(value)
    elif isinstance(node, list):
        for item in node:
            yield from _walk(item)


def mine(export: dict) -> tuple[list[dict], list[dict]]:
    """Split an export into (misparse cases, unanswered questions)."""
    cases: dict[tuple[str, str], dict] = {}
    unanswered: list[dict] = []
    for row in _walk(export):
        kind = row.get("kind")
        if kind == "misparse":
            wording = str(row.get("wording") or "").strip()
            meant = str(row.get("userMeant") or "").strip()
            if not wording or not meant or wording == meant:
                continue
            key = (wording, meant)
            count = int(row.get("count") or 1)
            existing = cases.get(key)
            if existing is None or count > int(existing.get("count") or 1):
                cases[key] = {
                    "wording": wording,
                    "userMeant": meant,
                    "understoodAs": str(row.get("understoodAs") or ""),
                    "slot": str(row.get("slot") or "free"),
                    "count": count,
                }
        elif kind == "unanswered-question":
            question = str(row.get("question") or "").strip()
            if question:
                unanswered.append({
                    "question": question,
                    "hits": int(row.get("hits") or 1),
                })
    mined = sorted(cases.values(),
                   key=lambda c: (-int(c["count"]), c["wording"]))
    unanswered.sort(key=lambda q: -int(q["hits"]))
    return mined, unanswered


def summary(cases: list[dict], unanswered: list[dict]) -> str:
    lines = [
        f"misparse cases: {len(cases)} unique "
        f"({sum(int(c['count']) for c in cases)} sightings)",
    ]
    by_slot = Counter(c["slot"] for c in cases)
    if by_slot:
        lines.append("by slot: " + ", ".join(
            f"{slot}={n}" for slot, n in by_slot.most_common()))
    lines.append("repeat offenders:")
    for case in cases[:10]:
        lines.append(
            f"  x{case['count']} [{case['slot']}] {case['wording']!r} "
            f"-> {case['userMeant']!r}")
    lines.append(f"unanswered questions (corpus gaps): {len(unanswered)}")
    for item in unanswered[:10]:
        lines.append(f"  x{item['hits']} {item['question']!r}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("export", help="training-export JSON to mine")
    parser.add_argument("--out", default=str(DEFAULT_OUT),
                        help="fixture JSON to write")
    args = parser.parse_args(argv)

    source = Path(args.export)
    if not source.is_file():
        print(f"export not found: {source}", file=sys.stderr)
        return 2
    try:
        export = json.loads(source.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"could not read export: {exc}", file=sys.stderr)
        return 2

    cases, unanswered = mine(export)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({
        "generatedFrom": source.name,
        "note": ("Runtime-generated from a training export by "
                 "tool/findings_to_fixtures.py. Each case must keep "
                 "misparsing until it is promoted to a permanent test."),
        "cases": cases,
    }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(summary(cases, unanswered))
    print(f"wrote {len(cases)} cases -> {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
