"""Direct contract tests for the extracted blockers cluster in journal_store.

The engine wrappers in pt_autopilot.py are pinned by test_learning_loop /
test_auto_learning; these pin the store functions themselves, with explicit
dependencies (synthetic journal rows, a fake ledger, a caller-owned cache
and lock) and no engine globals involved.
"""
import threading

import journal_store as js


def _row(kind, detail, device="", recovered=False, ts="2026-09-18 10:00:00"):
    return {"ts": ts, "kind": kind, "device": device, "detail": detail,
            "recovered": recovered}


class FakeLedger:
    """The slice of RunLedger the blockers cluster consumes."""

    def __init__(self, offenders=None, previous=None, exc=None):
        self._offenders = offenders or []
        self._previous = previous or {}
        self._exc = exc
        self.calls = []

    def previous(self, project):
        return dict(self._previous)

    def repeat_offenders(self, project, minimum=2):
        self.calls.append((project, minimum))
        if self._exc is not None:
            raise self._exc
        return [dict(row) for row in self._offenders]


def _rows_fn(rows, calls=None):
    def read():
        if calls is not None:
            calls.append(1)
        return list(rows)
    return read


# --- compute_blockers ------------------------------------------------------

def test_recurring_unrecovered_signature_becomes_blocker():
    rows = [
        _row("srv_fill_mismatch", "row read back wrong", device="SRV1"),
        _row("srv_fill_mismatch", "row read back wrong", device="SRV1"),
        _row("srv_fill_mismatch", "one-off", device="SRV1"),
    ]
    blockers = js.compute_blockers(
        "", journal_rows_fn=_rows_fn(rows), ledger=None)
    assert len(blockers) == 1, blockers
    (blocker,) = blockers
    assert blocker["kind"] == "srv_fill_mismatch"
    assert blocker["pattern"] == "row read back wrong"
    assert blocker["count"] == 2
    assert blocker["recovered"] == 0
    assert blocker["devices"] == ["SRV1"]
    assert blocker["reason"] == "row read back wrong"
    assert blocker["repeat"] is False


def test_recovered_only_signature_is_not_a_blocker():
    rows = [_row("cli_line_error", "line failed then recovered",
                 device="R1", recovered=True) for _ in range(3)]
    # A single recovery anywhere in the signature also disqualifies it:
    # the filter is `recovered == 0`, exactly as before the extraction.
    rows += [
        _row("srv_save_failed", "mostly bad", device="SRV1"),
        _row("srv_save_failed", "mostly bad", device="SRV1"),
        _row("srv_save_failed", "mostly bad", device="SRV1", recovered=True),
    ]
    assert js.compute_blockers(
        "", journal_rows_fn=_rows_fn(rows), ledger=None) == []


def test_compute_blockers_skips_noise_kinds():
    rows = ([_row("phase_state", "verification -> running")] * 2
            + [_row("run_finished", "issues: unrecovered=2")] * 2)
    assert js.compute_blockers(
        "", journal_rows_fn=_rows_fn(rows), ledger=None) == []


def test_compute_blockers_appends_repeat_offenders_from_ledger():
    ledger = FakeLedger(
        offenders=[{"action": "config_servers", "device": "SRV1",
                    "reason": "pool table never updated", "runs": 2}],
        previous={"ts": "2026-09-17 09:00:00"})
    blockers = js.compute_blockers(
        "office-net", journal_rows_fn=_rows_fn([]), ledger=ledger)
    assert blockers == [{
        "kind": "repeat_offender",
        "pattern": "config_servers on SRV1",
        "count": 2,
        "recovered": 0,
        "last": "2026-09-17 09:00:00",
        "reason": "pool table never updated",
        "devices": ["SRV1"],
        "repeat": True,
    }]
    # No project -> the ledger section is skipped entirely.
    assert js.compute_blockers(
        "", journal_rows_fn=_rows_fn([]), ledger=ledger) == []


# --- known_blockers (TTL memo over an explicit cache/lock) -----------------

def test_known_blockers_caches_by_ttl_and_keeps_cache_identity():
    rows = [_row("srv_fill_mismatch", "row read back wrong", device="SRV1")] * 2
    calls = []
    cache = {}
    lock = threading.Lock()
    first = js.known_blockers(
        "", journal_rows_fn=_rows_fn(rows, calls), ledger=None,
        cache=cache, lock=lock)
    assert len(calls) == 1
    assert list(cache) == ["|12"]  # the caller's dict was mutated in place

    second = js.known_blockers(
        "", journal_rows_fn=_rows_fn([], calls), ledger=None,
        cache=cache, lock=lock)
    assert len(calls) == 1, "second ask within the TTL must be served cached"
    assert second == first

    # Cached rows are handed out as copies, so mutating a result is safe.
    second[0]["count"] = 999
    assert js.known_blockers(
        "", journal_rows_fn=_rows_fn([], calls), ledger=None,
        cache=cache, lock=lock)[0]["count"] == 2

    cache.clear()
    assert js.known_blockers(
        "", journal_rows_fn=_rows_fn([], calls), ledger=None,
        cache=cache, lock=lock) == []
    assert len(calls) == 2


# --- unverified_actions / excluded_actions ---------------------------------

def test_unverified_actions_honours_resolved_statuses():
    results = {
        "a:R1": {"action": "a", "device": "R1", "status": "verified"},
        "b:R1": {"action": "b", "device": "R1", "status": "reused"},
        "c:R1": {"action": "c", "device": "R1", "status": "skipped"},
        "d:R1": {"action": "d", "device": "R1", "status": "recovered"},
        "e:R1": {"action": "e", "device": "R1", "status": "cached"},
        "f:R1": {"action": "f", "device": "R1", "status": "done"},
        "paste_cli:R1": {"action": "paste_cli", "device": "R1",
                         "status": "failed", "observed": "prompt not proven"},
        "config_pcs:PC1": {"action": "config_pcs", "device": "PC1",
                           "status": "error"},
        "mystery:PC2": {"action": "mystery", "device": "PC2"},
        "junk": "not a row dict",
    }
    expected = [
        {"action": "config_pcs", "device": "PC1", "reason": "error"},
        {"action": "mystery", "device": "PC2", "reason": "unrecorded"},
        {"action": "paste_cli", "device": "R1",
         "reason": "prompt not proven"},
    ]
    assert js.unverified_actions(results) == expected
    # A callable snapshot resolves identically.
    assert js.unverified_actions(lambda: results) == expected
    assert js.unverified_actions(None) == []
    assert js.unverified_actions({}) == []


def test_excluded_actions_lists_repeat_offenders_from_ledger():
    ledger = FakeLedger(offenders=[
        {"action": " paste_cli ", "device": " R1 ",
         "reason": "prompt", "runs": 2},
        {"action": "config_servers", "device": "SRV1",
         "reason": "x" * 200, "runs": 3},
        {"action": "", "device": "SRV1", "reason": "no action", "runs": 9},
    ])
    excluded = js.excluded_actions("lab", ledger=ledger)
    assert ledger.calls == [("lab", 2)]
    assert excluded == [
        {"action": "config_servers", "device": "SRV1",
         "reason": "x" * 160, "runs": 3},
        {"action": "paste_cli", "device": "R1", "reason": "prompt",
         "runs": 2},
    ]


def test_excluded_actions_empty_without_project_or_when_ledger_raises():
    ledger = FakeLedger(offenders=[{"action": "paste_cli", "device": "R1",
                                    "runs": 2}])
    assert js.excluded_actions("", ledger=ledger) == []
    assert js.excluded_actions("lab", ledger=FakeLedger(exc=RuntimeError())) == []
    assert js.excluded_actions("lab", ledger=None) == []


def test_excluded_actions_honours_resolved_statuses_via_unverified_snapshot():
    """Resolved rows never reach the ledger, so they can never be excluded.

    At record time the engine stores `still_failed=_unverified_actions()`;
    the ledger's repeat offenders are built from those rows only.  Feeding
    the store the same way pins that chain without the engine.
    """
    results = {
        "config_servers:SRV1": {"action": "config_servers",
                                "device": "SRV1", "status": "verified",
                                "observed": "ok"},
        "paste_cli:R1": {"action": "paste_cli", "device": "R1",
                         "status": "failed", "observed": "prompt not proven"},
    }
    still_failed = js.unverified_actions(results)
    assert still_failed == [{"action": "paste_cli", "device": "R1",
                             "reason": "prompt not proven"}]

    class LedgerFromStillFailed:
        def repeat_offenders(self, project, minimum=2):
            return [{**row, "runs": 2} for row in still_failed]

    assert js.excluded_actions("lab", ledger=LedgerFromStillFailed()) == [
        {"action": "paste_cli", "device": "R1",
         "reason": "prompt not proven", "runs": 2}]


# --- blocker_lines ----------------------------------------------------------

def test_blocker_lines_format_normal_and_repeat_rows():
    ledger = FakeLedger(
        offenders=[{"action": "config_servers", "device": "SRV1",
                    "reason": "pool table never updated", "runs": 2}],
        previous={"ts": "2026-09-17 09:00:00"})
    rows = [_row("srv_fill_mismatch", "row read back wrong", device="SRV1")] * 2
    blockers = js.compute_blockers(
        "office-net", journal_rows_fn=_rows_fn(rows), ledger=ledger)
    assert js.blocker_lines(blockers) == [
        "- [srv_fill_mismatch] row read back wrong "
        "(seen 2x, never recovered; devices: SRV1)",
        "- [repeat_offender] config_servers on SRV1 - "
        "pool table never updated (failed the same way in 2 consecutive runs)",
    ]
    assert js.blocker_lines([]) == []
    assert js.blocker_lines(None) == []
