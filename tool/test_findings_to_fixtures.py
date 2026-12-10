"""The findings miner: exports in, regression fixtures out."""
from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import pytest

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "findings_to_fixtures", _here / "findings_to_fixtures.py")
factory = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(factory)


def _export():
    return {
        "format": "netbuilder-training-export",
        "sections": [
            {"key": "findings", "rows": [
                {"kind": "misparse", "priority": "review",
                 "wording": "make me 40 pcs", "understoodAs": "40 PCs",
                 "userMeant": "make me 25 pcs", "slot": "count:pc",
                 "count": 3},
                {"kind": "misparse", "priority": "learned",
                 "wording": "make me 40 pcs", "understoodAs": "40 PCs",
                 "userMeant": "make me 25 pcs", "slot": "count:pc",
                 "count": 5},
                {"kind": "misparse", "priority": "review",
                 "wording": "2 routers", "understoodAs": "2 routers",
                 "userMeant": "2 routers routing ospf", "slot": "routing",
                 "count": 1},
                {"kind": "unanswered-question", "priority": "corpus-gap",
                 "question": "what is a floating static route?", "hits": 2},
                {"kind": "build-failure", "priority": "fix",
                 "project": "office", "failureKind": "timeout"},
            ]},
        ],
    }


def test_mines_dedupes_and_ranks_repeat_offenders():
    cases, unanswered = factory.mine(_export())
    assert len(cases) == 2
    # The repeated wording wins on count and sorts first.
    assert cases[0]["wording"] == "make me 40 pcs"
    assert cases[0]["count"] == 5
    assert cases[0]["slot"] == "count:pc"
    assert cases[1]["wording"] == "2 routers"
    assert unanswered == [
        {"question": "what is a floating static route?", "hits": 2}]


def test_skips_rows_without_a_real_correction():
    export = {"findings": [
        {"kind": "misparse", "wording": "", "userMeant": "x"},
        {"kind": "misparse", "wording": "same", "userMeant": "same"},
        {"kind": "misparse", "wording": "a b", "userMeant": "a b c",
         "count": 1},
    ]}
    cases, _ = factory.mine(export)
    assert [c["wording"] for c in cases] == ["a b"]


def test_main_writes_the_fixture_file(tmp_path, capsys):
    source = tmp_path / "export.json"
    source.write_text(json.dumps(_export()), encoding="utf-8")
    out = tmp_path / "fixtures" / "misparse_findings.json"

    assert factory.main([str(source), "--out", str(out)]) == 0

    fixture = json.loads(out.read_text(encoding="utf-8"))
    assert fixture["generatedFrom"] == "export.json"
    assert len(fixture["cases"]) == 2
    printed = capsys.readouterr().out
    assert "misparse cases: 2 unique (6 sightings)" in printed
    assert "count:pc=1" in printed
    assert "x5 [count:pc] 'make me 40 pcs'" in printed


def test_main_refuses_a_missing_export(tmp_path):
    assert factory.main([str(tmp_path / "nope.json")]) == 2


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(pytest.main([__file__, "-q"]))
