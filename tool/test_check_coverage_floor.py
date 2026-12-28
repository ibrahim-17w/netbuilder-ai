"""The coverage floor check: a report in, named shortfalls out."""
from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

import pytest

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "check_coverage_floor", _here / "check_coverage_floor.py")
floor = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = floor
_spec.loader.exec_module(floor)

DART = "lib/services/credential_redaction.dart"
PY = "sidecar/path_guard.py"


def _lcov(path: str, hit: int, total: int) -> str:
    return f"TN:\nSF:{path}\nLF:{total}\nLH:{hit}\nend_of_record\n"


def _coverage_json(path: str, hit: int, total: int) -> str:
    return json.dumps({"files": {str(floor.ROOT / path): {"summary": {
        "covered_lines": hit, "num_statements": total}}},
        "totals": {}})


def test_lcov_is_read_per_file():
    text = _lcov(DART, 30, 40) + _lcov("lib/services/engine_token.dart", 80, 80)
    measured = floor.parse_lcov(text)
    assert measured == {DART: (30, 40), "lib/services/engine_token.dart": (80, 80)}


def test_lcov_without_totals_is_counted_from_its_line_records():
    text = ("SF:lib/a.dart\nDA:1,1\nDA:2,0\nDA:3,3\nend_of_record\n")
    assert floor.parse_lcov(text) == {"lib/a.dart": (2, 3)}


def test_coverage_json_paths_become_repo_relative():
    measured = floor.parse_coverage_json(json.loads(_coverage_json(PY, 28, 32)))
    assert measured == {PY: (28, 32)}


def test_windows_separators_and_a_repo_prefix_are_normalised():
    assert floor._relative("lib\\services\\a.dart") == "lib/services/a.dart"
    assert floor._relative("./lib/services/a.dart") == "lib/services/a.dart"
    absolute = str(floor.ROOT / "lib" / "services" / "a.dart")
    assert floor._relative(absolute) == "lib/services/a.dart"


def test_a_report_made_from_the_sidecar_folder_still_matches_the_floor():
    # The shape coverage.py actually writes for the sidecar suite, which is
    # run from sidecar/: bare file names, not repo-relative paths. Against
    # the committed floor this used to report every Python file as absent.
    measured = floor.parse_coverage_json(json.loads(json.dumps({"files": {
        "model_gateway.py": {"summary": {"covered_lines": 86,
                                         "num_statements": 86}},
        "path_guard.py": {"summary": {"covered_lines": 10,
                                      "num_statements": 11}},
    }, "totals": {}})))
    rows = floor.review(measured, {"sidecar/model_gateway.py": 95.0,
                                   "sidecar/path_guard.py": 95.0})
    assert [(path, verdict) for path, verdict, _ in rows] == [
        ("sidecar/model_gateway.py", "ok"),
        ("sidecar/path_guard.py", "below"),
    ]


def test_an_absolute_path_with_another_drive_letter_case_still_matches():
    # Windows may hand back C:\NetBuilder\... for a checkout at c:\netbuilder,
    # which the repo-prefix strip cannot see.
    measured = {"C:/NetBuilder/sidecar/redaction.py": (8, 8)}
    assert floor.review(measured, {"sidecar/redaction.py": 95.0})[0][1] == "ok"


def test_one_name_in_two_folders_is_not_guessed():
    # A bare name that two report entries share cannot say which file was
    # measured, so it vouches for neither.
    measured = {"a/redaction.py": (8, 8), "b/redaction.py": (0, 8)}
    rows = floor.review(measured, {"sidecar/redaction.py": 95.0})
    assert rows[0][1] == "absent"


def test_a_same_named_file_in_another_folder_is_not_matched():
    # "tool/redaction.py" in the report is not the sidecar's redaction.py.
    measured = {"tool/redaction.py": (8, 8)}
    assert floor.review(measured, {"sidecar/redaction.py": 95.0})[0][1] == "absent"


def test_a_file_under_its_floor_fails_and_is_named(tmp_path, capsys):
    report = tmp_path / "lcov.info"
    report.write_text(_lcov(DART, 20, 40), encoding="utf-8")
    rules = tmp_path / "floor.json"
    rules.write_text(json.dumps({DART: 80.0}), encoding="utf-8")

    assert floor.main([str(report), "--floor", str(rules)]) == 1
    out = capsys.readouterr().out
    assert "below" in out and DART in out and "50.0%" in out


def test_a_file_missing_from_a_report_of_its_language_fails(tmp_path, capsys):
    report = tmp_path / "lcov.info"
    report.write_text(_lcov("lib/services/engine_token.dart", 80, 80),
                      encoding="utf-8")
    rules = tmp_path / "floor.json"
    rules.write_text(json.dumps({DART: 80.0}), encoding="utf-8")

    assert floor.main([str(report), "--floor", str(rules)]) == 1
    assert "absent" in capsys.readouterr().out


def test_other_languages_in_the_floor_are_left_to_their_own_report(tmp_path):
    rules = {DART: 80.0, PY: 90.0}
    rows = floor.review({DART: (40, 40)}, rules)
    assert [path for path, _, _ in rows] == [DART]
    assert rows[0][1] == "ok"


def test_a_floor_pointing_at_a_deleted_file_fails(tmp_path):
    rules = {"lib/services/renamed_away.dart": 50.0}
    rows = floor.review({DART: (40, 40)}, rules)
    assert rows == [("lib/services/renamed_away.dart", "stale",
                     "file no longer exists; re-point or drop the entry")]


def test_the_floor_is_inclusive_and_an_empty_file_counts_as_covered(tmp_path):
    assert floor.review({DART: (32, 40)}, {DART: 80.0})[0][1] == "ok"
    assert floor.review({DART: (0, 0)}, {DART: 80.0})[0][1] == "ok"


def test_an_unreadable_report_or_an_empty_floor_is_a_usage_error(tmp_path, capsys):
    assert floor.main([str(tmp_path / "missing.info")]) == 2
    assert "cannot read" in capsys.readouterr().err

    report = tmp_path / "lcov.info"
    report.write_text(_lcov(DART, 40, 40), encoding="utf-8")
    empty = tmp_path / "floor.json"
    empty.write_text("{}", encoding="utf-8")
    assert floor.main([str(report), "--floor", str(empty)]) == 2


def test_the_committed_floor_lists_existing_files_with_sane_numbers():
    """A floor entry that drifted would fail every run without protecting anything."""
    rules = json.loads(floor.DEFAULT_FLOOR.read_text(encoding="utf-8"))
    assert rules, "the floor file is empty"
    for path, minimum in rules.items():
        assert (floor.ROOT / path).is_file(), f"{path} does not exist"
        assert 0 < minimum <= 100, f"{path} has a nonsensical floor: {minimum}"
