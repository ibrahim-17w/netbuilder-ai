"""Failure-journal storage: aggregate, rotation, parsed-row cache, stats.

Extracted from pt_autopilot.py unchanged in behaviour (the engine keeps
thin wrappers under the old names, so call sites and tests are untouched).
Everything here works on the files/state the caller names: journal and
aggregate paths, the aggregate dict, the parsed-row cache and the engine
lock are passed in explicitly because the engine (and its tests) can
relocate or rebind them - wrappers resolve the current globals at call
time. The aggregate dict is mutated in place so its identity is stable
across folds and rebuilds.
"""
from __future__ import annotations

import json
import os
import time
import zipfile

try:
    import path_guard
    from redaction import redact_credentials
except ImportError:  # pragma: no cover - package import fallback
    from . import path_guard
    from .redaction import redact_credentials


def journal_signature(event: dict) -> str:
    """Stable 'the same mistake' identity: kind + normalized detail."""
    return (str(event.get("kind", "?"))
            + ":" + str(event.get("detail", "") or "").strip().lower()[:70])


def journal_source_stamp(journal_file: str):
    """(mtime_ns, size) of the journal, or None when it does not exist."""
    try:
        stat = os.stat(journal_file)
        return [stat.st_mtime_ns, stat.st_size]
    except Exception:
        return None


def load_agg(agg_file: str) -> dict:
    """Load the persisted aggregate, or a sentinel that forces a rebuild."""
    try:
        with open(agg_file, encoding="utf-8") as stream:
            data = json.load(stream)
        if (isinstance(data, dict) and isinstance(data.get("kinds"), dict)
                and isinstance(data.get("signatures"), dict)):
            return data
    except Exception:
        pass
    # `events` = -1 marks an aggregate that has never been built, so the
    # first read rebuilds from the journal instead of reporting zero.
    return {"events": -1, "kinds": {}, "signatures": {}}


def trim_agg_locked(agg: dict, max_signatures: int):
    """Bound the signature table so the aggregate cannot grow without limit.

    The most-seen signatures are kept; a signature that has fallen out is
    simply re-learned from the journal on the next full rebuild, so trimming
    only ever costs a re-read, never correctness. Caller holds the lock.
    """
    sigs = agg.get("signatures") or {}
    excess = len(sigs) - max_signatures
    if excess <= 0:
        return
    ordered = sorted(sigs.items(), key=lambda kv: kv[1].get("count", 0))
    for key, _ in ordered[:excess]:
        sigs.pop(key, None)


def save_agg_locked(agg: dict, agg_file: str):
    """Persist the aggregate (best-effort; a miss just forces a rebuild).
    Caller holds the lock."""
    try:
        temp = path_guard.ensure_no_traversal(agg_file) + ".tmp"
        with path_guard.open_state(temp, "w", encoding="utf-8") as stream:
            json.dump(agg, stream, separators=(",", ":"))
        os.replace(temp, agg_file)
    except Exception:
        pass


def agg_add(evt: dict, agg: dict, journal_file: str, agg_file: str, lock,
            max_signatures: int):
    """Fold one newly recorded event into the aggregate. Never raises."""
    try:
        kind = str(evt.get("kind", "?") or "?")
        recovered = evt.get("recovered")
        with lock:
            if agg.get("events", -1) < 0:
                return          # not built yet; the next read rebuilds
            agg["events"] = int(agg.get("events", 0)) + 1
            entry = agg["kinds"].setdefault(
                kind, {"count": 0, "recovered": 0})
            entry["count"] = int(entry.get("count", 0)) + 1
            if recovered:
                entry["recovered"] = int(entry.get("recovered", 0)) + 1
            sig = journal_signature(evt)
            s = agg["signatures"].setdefault(
                sig, {"kind": kind, "count": 0, "recovered": 0,
                      "last": "", "detail": str(evt.get("detail", ""))[:70]})
            s["count"] = int(s.get("count", 0)) + 1
            if recovered:
                s["recovered"] = int(s.get("recovered", 0)) + 1
            s["last"] = evt.get("ts", "")
            trim_agg_locked(agg, max_signatures)
            # Record the journal's new stamp so this incremental fold is not
            # immediately judged stale by the next read.
            agg["source"] = journal_source_stamp(journal_file)
            save_agg_locked(agg, agg_file)
    except Exception:
        # A failed fold only means the next read rebuilds - never fatal.
        try:
            with lock:
                agg["events"] = -1
        except Exception:
            pass


def rebuild_agg(rows: list, journal_file: str, agg: dict, agg_file: str,
                lock, max_signatures: int) -> dict:
    """Recompute the aggregate from the journal rows, once, under the lock.

    Mutates `agg` in place (its identity is stable across rebuilds) and
    returns it.
    """
    kinds: dict = {}
    sigs: dict = {}
    for e in rows:
        if not isinstance(e, dict):
            continue
        k = str(e.get("kind", "?") or "?")
        rec = e.get("recovered")
        entry = kinds.setdefault(k, {"count": 0, "recovered": 0})
        entry["count"] += 1
        if rec:
            entry["recovered"] += 1
        sig = journal_signature(e)
        s = sigs.setdefault(sig, {"kind": k, "count": 0, "recovered": 0,
                                  "last": "",
                                  "detail": str(e.get("detail", ""))[:70]})
        s["count"] += 1
        if rec:
            s["recovered"] += 1
        s["last"] = e.get("ts", "")
    agg_data = {"events": len(rows), "kinds": kinds, "signatures": sigs,
                "source": journal_source_stamp(journal_file)}
    with lock:
        agg.clear()
        agg.update(agg_data)
        trim_agg_locked(agg, max_signatures)
        save_agg_locked(agg, agg_file)
    return agg


def jsonl_cached(path: str, cache: dict, lock) -> list:
    """Parse a JSONL file, re-reading only when it actually changed."""
    try:
        stat = os.stat(path)
        stamp = (stat.st_mtime_ns, stat.st_size)
    except Exception:
        return []
    with lock:
        hit = cache.get(path)
        if hit and hit[0] == stamp:
            return hit[1]
    try:
        with open(path, encoding="utf-8") as f:
            rows = [json.loads(l) for l in f if l.strip()]
    except Exception:
        rows = []
    with lock:
        cache[path] = (stamp, rows)
    return rows


def journal_rows(journal_file: str, cache: dict, lock, limit: int = 3000) -> list:
    return jsonl_cached(journal_file, cache, lock)[-limit:]


def experience_rows(experience_file: str, cache: dict, lock,
                    limit: int = 200) -> list:
    return jsonl_cached(experience_file, cache, lock)[-max(1, min(1000, limit)):]


def aggregate(journal_file: str, agg: dict, agg_file: str, cache: dict, lock,
              max_signatures: int) -> dict:
    """The journal aggregate, rebuilt when it is missing OR the journal moved.

    The source stamp makes an external write (a test, a manual edit, a rotate)
    visible: an aggregate whose stamp no longer matches the journal is rebuilt
    rather than served stale.
    """
    stamp = journal_source_stamp(journal_file)
    with lock:
        built = agg.get("events", -1) >= 0
        same = agg.get("source") == stamp
        if built and same:
            return json.loads(json.dumps(agg))
    rows = journal_rows(journal_file, cache, lock)
    return rebuild_agg(rows, journal_file, agg, agg_file, lock, max_signatures)


def rotate_jsonl(path: str, max_bytes: int, cache: dict, lock, journal_file: str,
                 agg: dict, log) -> bool:
    """Archive a journal once it passes the cap. Never raises."""
    try:
        if os.path.getsize(path) < max_bytes:
            return False
        archive = path + ".1"
        try:
            if os.path.exists(archive):
                os.remove(archive)
        except Exception:
            pass
        os.replace(path, archive)
        with lock:
            cache.pop(path, None)
        # The aggregate described the file that was just archived; force a
        # rebuild from the fresh journal rather than serving stale counts.
        if path == journal_file:
            try:
                with lock:
                    agg["events"] = -1
            except Exception:
                pass
        log(f"journal rotated: {os.path.basename(path)} archived to "
            f"{os.path.basename(archive)}")
        return True
    except Exception:
        return False


def trim_experience(experience_file: str, max_entries: int, lock, cache: dict):
    """Keep only the newest `max_entries` rows.  Never raises.

    Checked by cheap line count first - the file is append-only text, so a
    count is far cheaper than a parse - and only rewritten when it is over.
    """
    try:
        with open(experience_file, encoding="utf-8") as f:
            lines = f.readlines()
        if len(lines) <= max_entries:
            return
        keep = lines[-max_entries:]
        temp = path_guard.ensure_no_traversal(experience_file) + ".tmp"
        with path_guard.open_state(temp, "w", encoding="utf-8") as f:
            f.writelines(keep)
        os.replace(temp, experience_file)
        with lock:
            cache.pop(experience_file, None)
    except Exception:
        pass


def write_experience(evt: dict, experience_file: str, lock, cache: dict, log,
                     max_entries: int = 4000):
    """Persist a compact, reusable learning record for meaningful events."""
    kind = evt.get("kind", "")
    if evt.get("recovered") is None or kind in {
            "phase_state", "inventory_done", "audit_done", "run_finished"}:
        return
    extra = evt.get("extra") or {}
    row = {
        "schema": 1,
        "ts": evt.get("ts", ""),
        "kind": kind,
        "device": evt.get("device", ""),
        "expected": extra.get("expected", ""),
        "observed": extra.get("observed", "") or extra.get("ocr", ""),
        "correction": extra.get("fallback", "")
        or extra.get("correction", ""),
        "result": "recovered" if evt.get("recovered") else "failed",
        "detail": evt.get("detail", "")[:240],
    }
    try:
        with open(experience_file, "a", encoding="utf-8") as f:
            f.write(json.dumps(row) + "\n")
        trim_experience(experience_file, max_entries, lock, cache)
    except Exception as e:
        log(f"experience memory write failed: {e}")


def diagnostics_redact(value) -> str:
    """Remove obvious credentials before a tester export is created."""
    return redact_credentials(value)[:500]


def diagnostics_event(row: dict) -> dict:
    """Keep diagnostics useful without exporting raw command/config text."""
    return {
        "ts": row.get("ts", ""),
        "kind": row.get("kind", ""),
        "device": row.get("device", ""),
        "recovered": row.get("recovered"),
        "detail": diagnostics_redact(row.get("detail", "")),
    }


def diagnostics_experience(row: dict) -> dict:
    return {
        "ts": row.get("ts", ""),
        "kind": row.get("kind", ""),
        "device": row.get("device", ""),
        "result": row.get("result", ""),
        "detail": diagnostics_redact(row.get("detail", "")),
    }


def diagnostics_export(include_screenshots: bool = False, app_log: str = "", *,
                       diagnostics_dir: str, journal_rows_fn, experience_rows_fn,
                       run: dict, learning_summary: dict, dev_mem: dict,
                       version: str, has_rpa: bool, tesseract_cmd,
                       shots_dir: str) -> dict:
    """Create an opt-in, redacted tester bundle without raw configs."""
    os.makedirs(diagnostics_dir, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    path = os.path.join(diagnostics_dir, f"netbuilder-diagnostics-{stamp}.zip")
    rows = journal_rows_fn(500)
    safe_run = {
        key: run.get(key)
        for key in ("sessionId", "phase", "devices_done", "devices_skipped",
                    "errors_recovered", "errors_unrecovered", "links_red",
                    "configs_verified", "links_failed", "security_failed",
                    "srv_rules_unverified", "srv_rules_verified",
                    "cli_mode_repairs", "cli_context_blocks",
                    "learning")
        if key in run
    }
    payload = {
        "schema": 1,
        "created": time.strftime("%Y-%m-%d %H:%M:%S"),
        "sidecarVersion": version,
        "rpa": bool(has_rpa),
        "ocr": bool(tesseract_cmd),
        "includeScreenshots": bool(include_screenshots),
        "run": safe_run,
        "journal": [diagnostics_event(row) for row in rows],
        "experiences": [diagnostics_experience(row)
                        for row in experience_rows_fn(300)],
        "learning": learning_summary,
        "deviceMemory": dev_mem,
        "serviceResults": run.get("service_results", []),
    }
    files = ["diagnostics.json"]
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(
            "diagnostics.json",
            redact_credentials(json.dumps(payload, indent=2)),
        )
        # The app already redacts its log before sending it. Run it through
        # the same choke point again in case a future caller sends raw text.
        if app_log:
            archive.writestr(
                "app.log",
                redact_credentials(str(app_log)[:300 * 1024]),
            )
            files.append("app.log")
        if include_screenshots and os.path.isdir(shots_dir):
            shot_paths = sorted(
                (os.path.join(shots_dir, name) for name in os.listdir(shots_dir)),
                key=lambda item: os.path.getmtime(item), reverse=True)
            total = 0
            for shot_path in shot_paths[:30]:
                if not os.path.isfile(shot_path):
                    continue
                size = os.path.getsize(shot_path)
                if total + size > 50 * 1024 * 1024:
                    continue
                archive.write(shot_path, os.path.join("shots",
                                                       os.path.basename(shot_path)))
                files.append(os.path.join("shots", os.path.basename(shot_path)))
                total += size
    return {"path": path, "files": files,
            "includeScreenshots": bool(include_screenshots)}


def journal_stats(agg: dict) -> dict:
    """Per-kind and per-signature hit/miss counts from an aggregate.

    A signature is kind + normalized detail - 'the same mistake' across
    runs (e.g. model click missed, same CLI line erroring).
    """
    sigs = agg.get("signatures") or {}
    return {"total": int(agg.get("events", 0)),
            "kinds": agg.get("kinds") or {},
            "signatures": sorted(sigs.items(),
                                 key=lambda kv: -kv[1].get("count", 0))[:40]}


def journal_suggestions(stats: dict) -> list:
    """Turn recurring failure patterns into concrete suggested rules.

    This is the 'notices the model click missed 3 runs in a row' layer:
    signature counts from real runs become one-click savable rules.
    """
    st = stats
    out = []
    kinds = st["kinds"]
    if kinds.get("placement_failed", {}).get("count", 0) >= 2:
        out.append("Placement keeps failing - run 'Teach Model' once, or "
                   "let the auto-tuner re-scan the model thumbnail strip.")
    if kinds.get("model_autotuned", {}).get("count", 0) >= 2:
        out.append("Model strip drifts often - check display scaling is "
                   "100% and PT is maximized before builds.")
    if kinds.get("link_red", {}).get("count", 0) >= 1:
        out.append("Links end up red after builds - verify router "
                   "interfaces get 'no shutdown' and cables land on the "
                   "configured ports.")
    if kinds.get("ping_test", {}).get("count", 0) >= 1:
        pt = kinds.get("ping_test", {})
        fails = int(pt.get("count", 0)) - int(pt.get("recovered", 0))
        if fails > 0:
            out.append("Ping tests failed - check PC IPs (Desktop > IP "
                       "Configuration) and that OSPF is advertised for "
                       "both LANs.")
    if kinds.get("pc_config_failed", {}).get("count", 0) >= 2:
        out.append("PC Desktop IP configuration keeps failing - teach "
                   "the IP Configuration tile or configure PCs manually.")
    if kinds.get("srv_service", {}).get("count", 0) >= 2:
        out.append("Server Services flows keep failing - the service "
                   "panels vary by PT version; open Services once "
                   "manually and compare the field labels with the "
                   "sidecar log's 'service field' lines.")
    if kinds.get("srv_save_failed", {}).get("count", 0) >= 2:
        out.append("Service values type in but the pool table never "
                   "updates - the Add/Save click lands wrong. Learned "
                   "button spots are evicted automatically; re-run once "
                   "so it re-learns the button, and keep PT maximized.")
    if kinds.get("srv_fill_mismatch", {}).get("count", 0) >= 3:
        out.append("Service-panel rows keep failing read-back - check "
                   "display scaling is 100%, PT is maximized and not "
                   "covered; wrong octet rows are reported in "
                   "failures.jsonl ('srv_fill_mismatch') with what the "
                   "row actually showed.")
    if kinds.get("srv_field_missing", {}).get("count", 0) >= 3:
        out.append("Service field labels are not being read - OCR "
                   "quality issue. Make sure PT is the front window "
                   "during runs; the autopilot refuses to blind-type "
                   "when it cannot see the box (this is intentional).")
    if kinds.get("srv_record_missing", {}).get("count", 0) >= 2:
        out.append("DNS records type in but never appear in the record "
                   "table - the Add click lands wrong. Check shots/"
                   "*_dns_fail.png; re-run once so the Add spot "
                   "re-learns.")
    if kinds.get("srv_plan_suspicious", {}).get("count", 0) >= 1:
        out.append("The plan's own values look inconsistent (start IP "
                   "outside the gateway/mask subnet, or bad max-users) "
                   "- the pools were typed anyway but will misbehave; "
                   "regenerate the plan.")
    if kinds.get("pc_wrong_panel", {}).get("count", 0) >= 1:
        out.append("Wrong Desktop app opened on a PC click - the "
                   "autopilot now verifies panel titles, closes wrong "
                   "panels and auto-learns the correct tile spots; "
                   "re-run to reinforce them.")
    if kinds.get("save_retried", {}).get("count", 0) >= 2:
        out.append("'write memory' keeps getting eaten after long output "
                   "- keep the post-'show' settle delay enabled.")
    if kinds.get("repair_pass_incomplete", {}).get("count", 0) >= 2:
        out.append("Auto-repair passes keep failing on the same actions - "
                   "the retry cap stops runaway loops, but teach the "
                   "offending panel/model spot once and the next run "
                   "should verify first try.")
    if kinds.get("repair_exhausted", {}).get("count", 0) >= 1:
        out.append("Some actions stayed unverified even after all "
                   "auto-repair passes - check shots/before.png vs "
                   "after.png and the failed items in /run_summary.")
    if kinds.get("window_not_found", {}).get("count", 0) >= 2:
        out.append("Device double-clicks miss canvas slots - re-place "
                   "devices or re-check remembered spots.")
    if kinds.get("setup_unresolvable", {}).get("count", 0) >= 2:
        out.append("Setup dialog keeps resisting 'no' - re-run the "
                   "affected device (Cables + CLI only) and keep PT "
                   "focused; the boot dialog needs the console awake.")
    for sig, s in st["signatures"]:
        if s["count"] >= 2 and not s["recovered"]:
            out.append(f"Recurring UNRECOVERED failure ({s['count']}x): "
                       f"{sig} - needs a new fallback or manual fix.")
        elif s["count"] >= 3 and s["recovered"] == s["count"]:
            out.append(f"'{sig.split(':', 1)[-1]}' errors but the fallback "
                       f"recovers it every time ({s['count']}x) - keep "
                       f"one-shot retries enabled.")
    seen = set()
    uniq = []
    for t in out:
        if t not in seen:
            seen.add(t)
            uniq.append(t)
    return uniq[:12]


# BLOCKERS: the cross-run loop-closer -----------------------------------
# A blocker is a recurring UNRECOVERED failure signature.  The kinds below
# are run bookkeeping rather than mistakes: every run emits them and none of
# them says anything a later run could act on, so including them would bury
# the real ones in noise.
JOURNAL_NOISE_KINDS = {
    "phase_state", "inventory_done", "audit_done", "run_finished",
    "cli_transition_skipped", "cli_plan_compiled", "run_started",
}
JOURNAL_BLOCKER_MIN_COUNT = 2
JOURNAL_BLOCKER_LIMIT = 12
BLOCKER_TTL_S = 20.0
# Actions that finished in a state nobody has to retry.
RESOLVED_ACTION_STATUSES = {"verified", "reused", "skipped", "recovered",
                            "cached", "done"}


def unverified_actions(action_results, resolved_statuses=None) -> list:
    """Every action result that did not end resolved.

    `action_results` is the engine's RUN["action_results"] snapshot (a dict
    of key -> result row) or a callable returning it; the caller resolves
    its current global at call time and passes the result in.  Shape
    matches the ledger's `stillFailed` rows.  `reason` prefers what the
    screen actually showed so a repeat offender is matched on evidence
    rather than on a status word.
    """
    if callable(action_results):
        action_results = action_results()
    resolved = (RESOLVED_ACTION_STATUSES if resolved_statuses is None
                else resolved_statuses)
    out = []
    for row in (action_results or {}).values():
        if not isinstance(row, dict):
            continue
        status = str(row.get("status", ""))
        if status in resolved:
            continue
        out.append({
            "action": str(row.get("action", "")),
            "device": str(row.get("device", "")),
            "reason": str(row.get("observed") or status or "unrecorded"),
        })
    out.sort(key=lambda item: (item["action"], item["device"]))
    return out


def compute_blockers(project: str = "",
                     limit: int = JOURNAL_BLOCKER_LIMIT, *,
                     journal_rows_fn, ledger,
                     noise_kinds=None, min_count=None) -> list:
    """Recurring unrecovered failures, plus this project's repeat offenders.

    `journal_suggestions()` turns the same data into advice for a human;
    this is the machine-readable form the planner and the in-run Gemini
    prompt consume, so a step the engine already knows is bad stops being
    regenerated on the next run.  `journal_rows_fn` and `ledger` are the
    caller's current journal reader and run ledger, passed in explicitly
    because the engine (and its tests) can relocate or rebind them.
    """
    noise = JOURNAL_NOISE_KINDS if noise_kinds is None else noise_kinds
    minimum = (JOURNAL_BLOCKER_MIN_COUNT if min_count is None
               else min_count)
    agg: dict = {}
    for event in journal_rows_fn():
        kind = str(event.get("kind", "?") or "?")
        if kind in noise:
            continue
        sig = journal_signature(event)
        row = agg.setdefault(sig, {
            "kind": kind,
            "pattern": str(event.get("detail", "") or "")[:70].strip().lower(),
            "count": 0, "recovered": 0, "last": "", "reason": "",
            "devices": [], "repeat": False,
        })
        row["count"] += 1
        if event.get("recovered"):
            row["recovered"] += 1
        stamp = str(event.get("ts", ""))
        if stamp >= row["last"]:
            row["last"] = stamp
            row["reason"] = str(event.get("detail", ""))[:200]
        device = str(event.get("device", "") or "").strip()
        if device and device not in row["devices"] and len(row["devices"]) < 6:
            row["devices"].append(device)
    out = [row for row in agg.values()
           if row["count"] >= minimum
           and row["recovered"] == 0]
    out.sort(key=lambda row: (row["count"], row["last"]), reverse=True)
    out = out[:limit]

    # REPEAT OFFENDERS: the ledger knows *where* the last run stopped, which
    # the journal cannot (it has no project).  These are the steps that have
    # now failed the same way in consecutive runs - the exact complaint this
    # layer exists to answer.
    if project and ledger is not None:
        previous = ledger.previous(project)
        for item in ledger.repeat_offenders(project)[:limit]:
            out.append({
                "kind": "repeat_offender",
                "pattern": f"{item.get('action')} on {item.get('device')}",
                "count": int(item.get("runs", 0)),
                "recovered": 0,
                "last": str(previous.get("ts", "")),
                "reason": str(item.get("reason", "")),
                "devices": [item["device"]] if item.get("device") else [],
                "repeat": True,
            })
    return out


def known_blockers(project: str = "", limit: int = JOURNAL_BLOCKER_LIMIT,
                   ttl: float = BLOCKER_TTL_S, *,
                   journal_rows_fn, ledger, cache, lock,
                   noise_kinds=None, min_count=None) -> list:
    """[compute_blockers] behind a short TTL memo (called per LLM ask).

    `cache` is the caller's blockers cache dict, mutated in place (never
    rebound) so its identity is stable; `lock` guards it.
    """
    key = f"{project or ''}|{int(limit)}"
    now = time.time()
    with lock:
        hit = cache.get(key)
        if hit and now - hit[0] < ttl:
            return [dict(row) for row in hit[1]]
    rows = compute_blockers(
        project, limit, journal_rows_fn=journal_rows_fn, ledger=ledger,
        noise_kinds=noise_kinds, min_count=min_count)
    with lock:
        cache[key] = (now, [dict(row) for row in rows])
    return rows


def excluded_actions(project: str = "", *, ledger) -> list:
    """Steps the planner must NOT re-emit verbatim for this project.

    `known_blockers` is advisory; this is the enforcement form.  A
    `repeat_offender` is a (action, device) pair that failed the same way in
    consecutive runs - the exact complaint this whole layer exists to answer.
    The planner consumes this list so a twice-failed step cannot be
    regenerated byte-for-byte and fail a third time.  A skip here is never
    silent: `blocker_lines` names it in the run report.
    """
    out = []
    if not project:
        return out
    try:
        offenders = ledger.repeat_offenders(project, minimum=2)
    except Exception:
        return out
    for item in offenders:
        action = str(item.get("action", "") or "").strip()
        device = str(item.get("device", "") or "").strip()
        if not action:
            continue
        out.append({
            "action": action,
            "device": device,
            "reason": str(item.get("reason", "") or "")[:160],
            "runs": int(item.get("runs", 0) or 0),
        })
    out.sort(key=lambda row: (-row["runs"], row["action"], row["device"]))
    return out


def blocker_lines(blockers) -> list:
    """Blockers rendered as prompt-ready one-liners.

    Takes the rows from `known_blockers`/`compute_blockers` (already
    resolved by the caller) and only formats them.
    """
    out = []
    for row in blockers or []:
        where = ", ".join(row.get("devices") or [])
        if row.get("repeat"):
            # Name the step first: "config_servers on SRV1" is what the
            # planner and the user need to recognise, not the OCR text.
            out.append(f"- [repeat_offender] {row.get('pattern')} - "
                       f"{row.get('reason')} (failed the same way in "
                       f"{row.get('count')} consecutive runs)")
            continue
        out.append(f"- [{row.get('kind')}] "
                   f"{row.get('reason') or row.get('pattern')} "
                   f"(seen {row.get('count')}x, never recovered"
                   f"{'; devices: ' + where if where else ''})")
    return out
