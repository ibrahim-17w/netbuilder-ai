"""The fuzzy-hit report: diagnostics logs in, ranked typo suggestions out."""
from __future__ import annotations

import importlib.util
import sys
import zipfile
from collections import Counter
from pathlib import Path

import pytest

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "fuzzy_hit_report", _here / "fuzzy_hit_report.py")
report = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = report
_spec.loader.exec_module(report)


def _log_text(counts: dict[tuple[str, str], int]) -> str:
    """One fuzzy-token line per sighting, so occurrences == turns."""
    lines: list[str] = []
    tick = 0
    for (typed, corrected), n in counts.items():
        for _ in range(n):
            stamp = (f"2026-01-01T00:{tick // 60:02d}:{tick % 60:02d}"
                     ".000Z")
            lines.append(f"[{stamp}] fuzzy-token: {typed}->{corrected}")
            tick += 1
    return "\n".join(lines) + "\n"


def _write_log(tmp_path: Path, name: str, text: str) -> Path:
    path = tmp_path / name
    path.write_text(text, encoding="utf-8")
    return path


def test_parses_pairs_and_counts_distinct_turns():
    text = (
        "[2026-01-01T00:00:00.000Z] fuzzy-token: "
        "firewoll->firewall, gatewaay->gateway\n"
        "[2026-01-01T00:01:00.000Z] fuzzy-token: firewoll->firewall\n"
        # The same pair twice in one turn: 2 occurrences, 1 distinct turn.
        "[2026-01-01T00:02:00.000Z] fuzzy-token: "
        "firewoll->firewall, firewoll->firewall\n"
        "[2026-01-01T00:03:00.000Z] other-kind: not a fuzzy record\n"
        "\n"
    )
    parsed = report.parse_text(text)
    assert parsed.pair_counts[("firewoll", "firewall")] == 4
    assert parsed.pair_turns[("firewoll", "firewall")] == 3
    assert parsed.pair_counts[("gatewaay", "gateway")] == 1
    assert parsed.pair_turns[("gatewaay", "gateway")] == 1
    assert parsed.turns == 3
    assert parsed.total_hits == 5
    assert parsed.unique_pairs == 2
    assert parsed.skipped_lines == 0
    assert parsed.skipped_pairs == 0


def test_malformed_fuzzy_lines_are_skipped_and_counted():
    text = (
        "[2026-01-01T00:00:00.000Z] fuzzy-token: routr->router\n"
        "[2026-01-01T00:01:00.000Z] fuzzy-token: boguspair\n"
        "[2026-01-01T00:02:00.000Z] fuzzy-token: ->router\n"
        "[2026-01-01T00:03:00.000Z] fuzzy-token:\n"
        "[2026-01-01T00:04:00.000Z] fuzzy-token: router->router\n"
        # One good pair survives alongside one bad chunk on the same line.
        "[2026-01-01T00:05:00.000Z] fuzzy-token: swtich->switch, bogus\n"
        "[2026-01-01T00:06:00.000Z] build-failure: timeout\n"
    )
    parsed = report.parse_text(text)
    assert parsed.pair_counts == Counter({
        ("routr", "router"): 1,
        ("swtich", "switch"): 1,
    })
    assert parsed.turns == 2
    # Four fuzzy-token lines yielded nothing usable; five chunks were bad.
    assert parsed.skipped_lines == 4
    assert parsed.skipped_pairs == 5


def test_threshold_filter_and_ranking():
    parsed = report.parse_text(_log_text({
        ("routr", "router"): 2,
        ("firewoll", "firewall"): 3,
        ("gatewaay", "gateway"): 1,  # below the default threshold of 2
    }))
    suggested, ambiguous = report.classify_pairs(
        parsed.pair_counts, parsed.pair_turns)
    # Ranked by count descending: firewoll (x3) before routr (x2).
    assert [(h.typed, h.corrected, h.count) for h in suggested] == [
        ("firewoll", "firewall", 3),
        ("routr", "router", 2),
    ]
    assert ambiguous == []
    assert all(h.typed != "gatewaay" for h in suggested + ambiguous)

    # A higher --min-count filters everything out here.
    suggested, ambiguous = report.classify_pairs(
        parsed.pair_counts, parsed.pair_turns, min_count=4)
    assert suggested == []
    assert ambiguous == []


def test_consistency_grouping_add_vs_ambiguous():
    parsed = report.parse_text(_log_text({
        ("routr", "router"): 9,
        ("routr", "routers"): 2,      # dominant pair is 9/11 = 81.8%
        ("servr", "server"): 3,
        ("servr", "serve"): 2,        # 3/5 = 60%: no dominant correction
        ("lapop", "laptop"): 8,
        ("lapop", "laptops"): 2,      # exactly 80%: not > 80%, ambiguous
    }))
    suggested, ambiguous = report.classify_pairs(
        parsed.pair_counts, parsed.pair_turns)

    assert [(h.typed, h.corrected) for h in suggested] == [
        ("routr", "router")]
    assert suggested[0].consistency == pytest.approx(9 / 11)

    ambiguous_pairs = {(h.typed, h.corrected) for h in ambiguous}
    # The non-dominant routr pair is ambiguous even though its typed
    # token is consistent overall; so are both exactly-80% lapop pairs.
    assert ambiguous_pairs == {
        ("routr", "routers"),
        ("servr", "server"),
        ("servr", "serve"),
        ("lapop", "laptop"),
        ("lapop", "laptops"),
    }
    laptop = next(h for h in ambiguous
                  if (h.typed, h.corrected) == ("lapop", "laptop"))
    assert laptop.consistency == pytest.approx(0.8)


def test_main_prints_ranked_grouped_summary(tmp_path, capsys):
    source = _write_log(tmp_path, "netbuilder.log", _log_text({
        ("firewoll", "firewall"): 3,
        ("routr", "router"): 2,
        ("gatewaay", "gateway"): 2,
        ("gatewaay", "gate"): 2,
    }))

    assert report.main([str(source)]) == 0

    printed = capsys.readouterr().out
    assert ("fuzzy-token hits: 9 occurrence(s) in 9 turn(s), "
            "4 unique pair(s)") in printed
    assert "skipped: 0 malformed line(s) (0 malformed pair(s))" in printed
    suggested_section, ambiguous_section = printed.split(
        "ambiguous - review:")
    assert "add to _typos:" in suggested_section
    assert "'firewoll' -> 'firewall'" in suggested_section
    assert suggested_section.index("x3") < suggested_section.index("x2")
    assert "'routr' -> 'router'" in suggested_section
    assert "'gatewaay' -> 'gateway'" in ambiguous_section
    assert "'gatewaay' -> 'gate'" in ambiguous_section


def test_main_aggregates_multiple_files_and_zip(tmp_path, capsys):
    first = _write_log(tmp_path, "a.log", _log_text({
        ("firewoll", "firewall"): 1,
        ("routr", "router"): 1,
    }))
    second = _write_log(tmp_path, "pasted.txt", _log_text({
        ("gatewaay", "gateway"): 1,
    }))
    archive = tmp_path / "diagnostics.zip"
    with zipfile.ZipFile(archive, "w") as zipped:
        zipped.writestr("diagnostics/netbuilder.log", _log_text({
            ("firewoll", "firewall"): 1,
            ("routr", "router"): 1,
        }))
        zipped.writestr("notes.txt", "no fuzzy records here\n")

    # Each pair reaches the threshold of 2 only across inputs.
    assert report.main([str(first), str(second), str(archive)]) == 0

    printed = capsys.readouterr().out
    assert "5 occurrence(s) in 5 turn(s), 3 unique pair(s)" in printed
    # firewoll and routr tie at x2; typed-token order breaks the tie.
    assert "x2 'firewoll' -> 'firewall' (2 turn(s), 100.0% of 'firewoll')" \
        in printed
    assert "x2 'routr' -> 'router'" in printed
    assert "'gatewaay'" not in printed.split("below threshold:")[1] \
        .split("add to _typos:")[0]


def test_zip_falls_back_to_member_containing_fuzzy_token(tmp_path, capsys):
    archive = tmp_path / "export.zip"
    with zipfile.ZipFile(archive, "w") as zipped:
        zipped.writestr("pasted-diagnostics.txt", _log_text({
            ("swtich", "switch"): 2,
        }))
        zipped.writestr("photo.png", b"\x89PNG not really a png")

    assert report.main([str(archive)]) == 0

    printed = capsys.readouterr().out
    assert "x2 'swtich' -> 'switch'" in printed


def test_dart_out_writes_only_suggested_entries_sorted(tmp_path, capsys):
    source = _write_log(tmp_path, "netbuilder.log", _log_text({
        ("routr", "router"): 3,
        ("firewoll", "firewall"): 5,
        ("servr", "server"): 2,
        ("servr", "serve"): 2,  # ambiguous: must not reach the snippet
    }))
    dart_out = tmp_path / "suggested" / "typos_snippet.dart"

    assert report.main([str(source), "--dart-out", str(dart_out)]) == 0

    snippet = dart_out.read_text(encoding="utf-8")
    assert snippet.startswith("// Suggested additions to _typos")
    assert "Paste the lines below inside the _typos map literal" in snippet
    assert "    'firewoll': 'firewall', // x5 in 5 turn(s)" in snippet
    assert "    'routr': 'router', // x3 in 3 turn(s)" in snippet
    # Sorted by count descending, suggested pairs only.
    assert snippet.index("'firewoll'") < snippet.index("'routr'")
    assert "'servr':" not in snippet
    assert snippet.endswith("\n")

    printed = capsys.readouterr().out
    assert f"wrote 2 suggested entries -> {dart_out}" in printed


def test_dart_snippet_without_suggestions_is_comment_only():
    parsed = report.parse_text(_log_text({("once", "only"): 1}))
    suggested, _ambiguous = report.classify_pairs(
        parsed.pair_counts, parsed.pair_turns)
    snippet = report.dart_snippet(suggested)
    assert suggested == []
    assert "(no consistent pairs met the threshold" in snippet
    assert "'once':" not in snippet


def test_dart_out_refuses_to_overwrite_the_app_table(tmp_path):
    source = _write_log(tmp_path, "netbuilder.log", _log_text({
        ("firewoll", "firewall"): 3,
    }))
    app_table = report.REPO_ROOT / "lib" / "services" / "casual_english.dart"
    before = app_table.read_text(encoding="utf-8")

    assert report.main([str(source), "--dart-out", str(app_table)]) == 2
    assert app_table.read_text(encoding="utf-8") == before


def test_missing_input_exits_2(tmp_path, capsys):
    assert report.main([str(tmp_path / "nope.log")]) == 2
    assert "input not found" in capsys.readouterr().err

    assert report.main([str(tmp_path / "nope.zip")]) == 2
    assert "input not found" in capsys.readouterr().err


def test_log_without_fuzzy_hits_is_an_empty_report_not_an_error(
        tmp_path, capsys):
    source = _write_log(
        tmp_path, "netbuilder.log",
        "[2026-01-01T00:00:00.000Z] build-failure: timeout\n")

    assert report.main([str(source)]) == 0

    printed = capsys.readouterr().out
    assert "0 occurrence(s) in 0 turn(s), 0 unique pair(s)" in printed
    assert printed.count("(none above threshold)") == 2


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(pytest.main([__file__, "-q"]))
