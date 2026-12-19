"""Test isolation for the cross-run learning stores.

`LlmRejectionStore`, `RunLedger`, `CapabilityMap` and `CorrectionStore` are
real files in the sidecar folder, and so are the learned-coordinate caches
`pc_tiles.json` and `srv_memory.json`.  Without this fixture a test that records a rejected ask (or
a still-failed action) leaves it on disk, and the next test run inherits it.
That is not hypothetical: two `test_llm_stuck_loop.py` tests became
order-dependent because a second call for the same (line, mode, error)
triple was correctly skipped as "already asked and rejected twice", so no
suggestion was ever applied and `llm_fixes_applied` stayed at 0.

Pointing the stores at a throwaway directory per test keeps every suite
independent, and keeps the developer's own learning memory out of the
results.
"""
from __future__ import annotations

import pytest

import learning_memory as lm
import pt_autopilot as pt


@pytest.fixture(autouse=True)
def isolated_learning_stores(tmp_path_factory, monkeypatch):
    """Give every test its own empty copies of the cross-run stores."""
    root = tmp_path_factory.mktemp("learning-stores")
    monkeypatch.setattr(
        pt, "LLM_MEMORY", lm.LlmRejectionStore(str(root / "llm.json")))
    monkeypatch.setattr(
        pt, "RUN_LEDGER", lm.RunLedger(str(root / "ledger.json")))
    monkeypatch.setattr(
        pt, "CAPABILITIES", lm.CapabilityMap(str(root / "cap.json")))
    monkeypatch.setattr(
        pt, "CORRECTIONS", lm.CorrectionStore(str(root / "corrections.json")))
    # The learned-coordinate stores are files too, and a test that teaches a
    # spot (or quarantines one) otherwise writes into the developer's own
    # pc_tiles.json / srv_memory.json - and then inherits it back on the next
    # run.  Point them at the throwaway directory as well, and start empty so
    # no test can depend on what an earlier one learned.
    monkeypatch.setattr(pt, "PC_LEARNED_FILE", str(root / "pc_tiles.json"))
    monkeypatch.setattr(pt, "SRV_MEM_FILE", str(root / "srv_memory.json"))
    monkeypatch.setattr(pt, "PC_LEARNED", {})
    monkeypatch.setattr(pt, "SRV_MEM", {"fields": {}, "buttons": {}})
    # The offline .pkt generation learning store is a real file too, and
    # any test that generates a .pkt writes to it.
    monkeypatch.setenv("NETBUILDER_PKT_LEARNING",
                       str(root / "pkt_learning.json"))
    # A generated save must never land in the repository.  The artifact
    # directory is overridable (NETBUILDER_PKT_DIR) and a few tests already
    # point it at tmp_path themselves; covering the rest here means a
    # developer's leftover pkt_output/ can neither be inherited nor trip the
    # overwrite guard that made test_device_palette fail on a dirty tree.
    monkeypatch.setenv("NETBUILDER_PKT_DIR", str(root / "pkt_output"))
    try:
        import pkt_learning as pl
        pl.reset()
    except Exception:  # noqa: BLE001 - isolation is best-effort
        pass
    pt._JSONL_CACHE.clear()
    pt._BLOCKERS_CACHE.clear()
    # Process-wide mutable state: a test that configures an LLM key, flips
    # AUTO_LEARN or triggers an auto-suggest can otherwise leak into the next
    # file (test_learning_loop's configured key made test_auto_learning's
    # "no budget" tests pass a live LLM check). Snapshot the dicts/sets that
    # tests mutate in place and restore them after each test.
    llm_snapshot = dict(pt.LLM)
    auto_learn_snapshot = dict(pt.AUTO_LEARN)
    ai_suggest_snapshot = dict(pt.AI_SUGGEST)
    asked_snapshot = set(pt.LLM_ASKED)
    yield root
    pt.LLM.clear()
    pt.LLM.update(llm_snapshot)
    pt.AUTO_LEARN.clear()
    pt.AUTO_LEARN.update(auto_learn_snapshot)
    pt.AI_SUGGEST.clear()
    pt.AI_SUGGEST.update(ai_suggest_snapshot)
    pt.LLM_ASKED.clear()
    pt.LLM_ASKED.update(asked_snapshot)
    pt.LLM_PER_DEVICE.clear()
    pt._AUTO_SUGGEST_LAST.clear()
    pt._JSONL_CACHE.clear()
    pt._BLOCKERS_CACHE.clear()
