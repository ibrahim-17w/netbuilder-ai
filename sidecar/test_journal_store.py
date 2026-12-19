"""Direct contract tests for the extracted journal store.

The engine wrappers in pt_autopilot.py are pinned by test_learning_loop /
test_auto_learning / test_diagnostics_redaction; these pin the store
itself, above all that an incrementally folded aggregate is identical to
one rebuilt from the journal (the cache-correctness claim the extraction
must preserve).
"""
import json
import threading
from pathlib import Path

import journal_store as js


def _row(kind, detail, recovered=None, ts="2026-01-01 00:00:00"):
    return {"ts": ts, "kind": kind, "detail": detail, "recovered": recovered}


def _write(path, rows):
    Path(path).write_text(
        "".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")


def test_incremental_aggregate_matches_rebuild(tmp_path):
    journal = str(tmp_path / "failures.jsonl")
    agg_file = str(tmp_path / "agg.json")
    rows = [
        _row("cli_error", "bad command X", recovered=False),
        _row("cli_error", "bad command X", recovered=True),
        _row("placement_failed", "missed slot", recovered=False),
    ]
    _write(journal, rows)
    lock = threading.Lock()
    cache = {}

    agg = js.load_agg(agg_file)
    assert agg["events"] == -1  # missing file forces the first rebuild

    result = js.rebuild_agg(
        js.journal_rows(journal, cache, lock), journal, agg, agg_file, lock, 400)
    assert result is agg
    assert agg["events"] == 3
    assert agg["kinds"]["cli_error"] == {"count": 2, "recovered": 1}

    # Fold one more event incrementally, then append it to the journal and
    # rebuild: kinds/signatures must agree exactly.
    extra = _row("cli_error", "bad command X", recovered=False,
                 ts="2026-01-01 00:03:00")
    js.agg_add(extra, agg, journal, agg_file, lock, 400)
    assert agg["events"] == 4
    with open(journal, "a", encoding="utf-8") as f:
        f.write(json.dumps(extra) + "\n")
    snapshot = json.loads(json.dumps(
        {"kinds": agg["kinds"], "signatures": agg["signatures"]}))
    rebuilt = js.rebuild_agg(
        js.journal_rows(journal, cache, lock), journal, agg, agg_file, lock, 400)
    assert rebuilt["events"] == 4
    assert rebuilt["kinds"] == snapshot["kinds"]
    assert rebuilt["signatures"] == snapshot["signatures"]


def test_rotate_archives_and_invalidates(tmp_path):
    journal = str(tmp_path / "failures.jsonl")
    _write(journal, [_row("k", "d")])
    cache = {journal: ((1, 2), [{"stale": True}])}
    agg = {"events": 5, "kinds": {}, "signatures": {}}
    lock = threading.Lock()
    logs = []

    assert js.rotate_jsonl(journal, 10, cache, lock, journal, agg, logs.append) is True
    assert not open(journal + ".1", encoding="utf-8").read().strip() == ""
    assert journal not in cache
    assert agg["events"] == -1  # aggregate described the archived file
    assert logs and "journal rotated" in logs[0]

    # Under the cap: no-op.
    _write(journal, [_row("k", "d")])
    assert js.rotate_jsonl(journal, 1024 * 1024, cache, lock, journal, agg,
                           logs.append) is False


def test_stats_and_suggestions_from_aggregate():
    agg = {
        "events": 3,
        "kinds": {
            "placement_failed": {"count": 2, "recovered": 0},
            "ping_test": {"count": 3, "recovered": 1},
        },
        "signatures": {
            "ping_test:timeout": {"kind": "ping_test", "count": 2,
                                  "recovered": 0, "last": "", "detail": "t"},
        },
    }
    stats = js.journal_stats(agg)
    assert stats["total"] == 3
    assert stats["signatures"][0][0] == "ping_test:timeout"
    suggestions = js.journal_suggestions(stats)
    assert any("Placement keeps failing" in s for s in suggestions)
    assert any("Recurring UNRECOVERED" in s for s in suggestions)
