"""The Packet Tracer feature inventory tool: help pages in, names and data out."""
from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

import pytest

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "pt_reference_features", _here / "pt_reference_features.py")
features = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = features
_spec.loader.exec_module(features)


# --- pages into items -------------------------------------------------------


def test_every_help_page_lands_in_one_area():
    assert features.area_for("workspace_logical.html") == "logical-workspace"
    assert features.area_for("config_PCs.htm") == "device-end-devices"
    assert features.area_for("model_layer3IP.html") == "model-layer3-ip"
    assert features.area_for("mode_simulation_pducolor.htm") == "mode-simulation"
    # Accessibility pages are one area of their own, physical or not.
    assert features.area_for("workspace_physical_accessibility.html") == "accessibility"
    assert features.area_for("workspace_physical.html") == "physical-workspace"
    assert features.area_for("whatsNew.html") == features.area_for("WHATSNEW.HTM")
    assert features.area_for("somethingElse.html") == "files-misc"


@pytest.mark.parametrize("page, reason", [
    ('<html><head><meta http-equiv="refresh" content="0;url=main.html"></head></html>',
     "redirect stub: meta refresh to main.html"),
    ("<html><frameset cols='20%,80%'></frameset></html>", "frameset shell"),
    ("<html><body>" + '<a href="a.html" target="content">a</a>' * 5 + "</body></html>",
     "help viewer navigation frame"),
    ('<html><head><script src="search.js"></script></head><body>Search</body></html>',
     "search page"),
])
def test_pages_that_are_not_content_say_why(page, reason):
    assert features.skip_reason("x.html", page).startswith(reason)


def test_a_content_page_is_not_skipped():
    assert features.skip_reason("x.html", "<html><body><p>Hello</p></body></html>") is None


PAGE = """<html><head><title>Logical Workspace</title></head><body>
<p class="MainHeading1">Logical Workspace</p>
<p class="MainHeading2">Moving Around</p>
<p>Click the <strong>Select</strong> tool to move devices. The <strong>Options &gt; Preferences</strong> dialog holds the settings. Packet Tracer does not support editing several devices at once.</p>
<ul>
<li>Zoom In: enlarges the view</li>
<li>Device Palette</li>
</ul>
<table summary="Toolbar buttons"><tr><th>Button</th><th>What it does</th></tr>
<tr><td>Select</td><td>Moves devices</td></tr>
<tr><td>Delete</td><td>Removes a device</td></tr>
</table>
</body></html>"""


def _triples(page):
    return [(item["kind"], item["label"], item["detail"]) for item in page.items]


def test_one_page_yields_its_headings_names_rows_and_limits():
    page = features.extract_page("workspace_logical.html", PAGE)
    items = _triples(page)
    # The first level-1 heading names the page instead of being an item.
    assert page.title == "Logical Workspace"
    assert ("heading", "Moving Around", "") in items
    # A name the text emphasises, typed by the word after it; a menu path.
    assert ("tool", "Select", "tool") in items
    assert ("menu", "Options > Preferences", "") in items
    # List items: "Term: rest" splits into label and detail.
    assert ("label", "Zoom In", "enlarges the view") in items
    assert ("label", "Device Palette", "") in items
    # Data rows: the first cell is the label, the rest is the detail.
    assert ("table-row", "Select", "Moves devices") in items
    assert ("table-row", "Delete", "Removes a device") in items
    # A stated limitation is kept, and tagged as one.
    limits = [item for item in page.items if item["label"].startswith("Packet Tracer does not support")]
    assert len(limits) == 1 and limits[0]["kind"] == "label" and limits[0]["detail"]
    # Every item is recorded under the section it was found in; a heading is
    # not inside one.
    assert {item.get("section") for item in page.items if item["kind"] != "heading"} == {
        "Moving Around"}
    assert page.shortcuts == [] and page.tables == []


SHORTCUTS = """<html><head><title>Keyboard Shortcuts</title></head><body>
<p class="MainHeading1">Keyboard Shortcuts</p>
<table summary="Supported keyboard shortcuts" class="tableModules">
<tr><th colspan="2"><em>Shortcut</em></th><th><em>Action</em></th></tr>
<tr><th><em>Windows/Ubuntu</em></th><th><em>Mac</em></th></tr>
<tr><td>Ctrl + N</td><td></td><td>Open a new file</td></tr>
<tr><td>Alt + Backspace</td><td>Delete</td><td>Delete the selected item</td></tr>
</table>
</body></html>"""


def test_the_shortcut_table_becomes_shortcuts_per_platform():
    page = features.extract_page("keyboardShortcuts.htm", SHORTCUTS)
    assert page.shortcuts == [
        {"keys": "Ctrl+N", "action": "Open a new file", "page": "keyboardShortcuts.htm",
         "platform": "Windows/Ubuntu"},
        {"keys": "Alt+Backspace", "action": "Delete the selected item",
         "page": "keyboardShortcuts.htm", "platform": "Windows/Ubuntu"},
        {"keys": "Delete", "action": "Delete the selected item", "page": "keyboardShortcuts.htm",
         "platform": "Mac"},
    ]
    assert ("shortcut", "Ctrl+N", "Open a new file") in _triples(page)


CONSTANTS = """<html><head><title>Time Constants</title></head><body>
<p class="MainHeading1">Time Constants</p>
<table summary="Time constants"><tr><th>Constant</th><th>Seconds</th><th>Minutes</th></tr>
<tr><td>ARP broadcast</td><td>60</td><td></td></tr>
</table>
</body></html>"""


def test_the_documented_constants_are_kept_verbatim():
    page = features.extract_page("timeConstants.htm", CONSTANTS)
    assert page.tables == [{"page": "timeConstants.htm", "title": "Time constants",
                            "columns": ["Constant", "Seconds", "Minutes"],
                            "rows": [["ARP broadcast", "60", ""]]}]
    # On any other page the same table is rows only.
    other = features.extract_page("elsewhere.htm", CONSTANTS)
    assert other.tables == [] and ("table-row", "ARP broadcast", "Seconds: 60") in _triples(other)


# --- the whole folder -------------------------------------------------------


def _help_root(root: Path) -> Path:
    pages = root / "Cisco Packet Tracer 9.0.0" / "help" / "default"
    pages.mkdir(parents=True)
    (pages / "workspace_logical.html").write_text(PAGE, encoding="utf-8")
    (pages / "keyboardShortcuts.htm").write_text(SHORTCUTS, encoding="utf-8")
    (pages / "timeConstants.htm").write_text(CONSTANTS, encoding="utf-8")
    (pages / "redirect.html").write_text(
        '<html><head><meta http-equiv="refresh" content="0;url=workspace_logical.html"'
        '</head></html>', encoding="utf-8")
    (pages / "prose.html").write_text(
        "<html><body><p>This page only explains something in running text.</p></body></html>",
        encoding="utf-8")
    (pages / "CLI_routers.html").write_text("<html><body>commands</body></html>", encoding="utf-8")
    (pages / "style.css").write_text("body { color: black }", encoding="utf-8")
    (pages / "images").mkdir()
    (pages / "images" / "button.png").write_bytes(b"\x89PNG")
    return pages


def test_every_entry_of_the_help_folder_ends_up_in_exactly_one_list(tmp_path):
    inventory = features.build_inventory(_help_root(tmp_path))
    assert inventory["schema"] == 1
    assert inventory["source"]["version"] == "9.0.0"
    # Areas come in the tool's own order, and only those with pages.
    assert [area["id"] for area in inventory["areas"]] == [
        "keyboard-shortcuts", "logical-workspace", "constants-time"]
    assert inventory["totals"]["pages"] == 3
    assert len(inventory["shortcuts"]) == 3
    assert [(table["page"], len(table["rows"])) for table in inventory["tables"]["timeConstants"]] == [
        ("timeConstants.htm", 1)]
    assert inventory["tables"]["portConstants"] == []
    skipped = {entry["file"]: entry["reason"] for entry in inventory["skipped"]}
    assert skipped == {
        "CLI_routers.html": "CLI command reference page; inventoried by tool/pt_reference_commands.py",
        "images/": "help images (1 files)",
        "redirect.html": "redirect stub: meta refresh to workspace_logical.html",
        "style.css": "stylesheet",
    }
    assert [(entry["file"], entry["area"]) for entry in inventory["unparsed"]] == [
        ("prose.html", "files-misc")]
    assert inventory["unparsed"][0]["reason"].startswith("prose only")
    listed = (len(inventory["pages"]) + len(inventory["skipped"]) + len(inventory["unparsed"]))
    assert listed == 8  # every entry on disk, counted once
    assert inventory["boilerplate"] == []


def test_navigation_labels_found_everywhere_are_dropped_and_reported():
    def page(file, items):
        return {"file": file,
                "items": [{"kind": kind, "label": label, "detail": ""} for kind, label in items]}

    pages = [page(f"{letter}.html", [("label", "Table of Contents"), ("heading", "Overview")])
             for letter in "abcdef"]
    pages[0]["items"] += [{"kind": "label", "label": "Repeat", "detail": ""} for _ in range(5)]
    found = {(entry["scope"], entry["label"]): entry for entry in features.find_boilerplate(pages)}
    # Shared by at least five pages and half of them: the navigation label, and
    # with it a heading every page of this set carries. Labels are matched
    # ignoring case, and reported in that case.
    assert sorted(found) == [("page", "repeat"), ("pages", "overview"), ("pages", "table of contents")]
    assert found[("pages", "table of contents")]["pages"] == 6
    assert found[("page", "repeat")]["repeats"] == 5
    assert all(not record["items"] for record in pages)


# --- output and the command line -------------------------------------------


def test_the_json_puts_one_record_per_line_and_loads_back():
    value = {"schema": 1, "pages": [{"file": "a.html", "items": [
        {"kind": "label", "label": "Zoom In", "detail": "enlarges the view"}]}, {"file": "b.html"}],
        "skipped": [], "empty": {}}
    text = features.format_json(value)
    assert json.loads(text) == value
    assert '    {"file": "b.html"}\n' in text and '"skipped": []' in text and '"empty": {}' in text
    assert text.endswith("\n}")


def test_the_help_root_is_found_from_the_install_folder_or_the_pages_folder(tmp_path):
    assert features.resolve_help_root(tmp_path / "nowhere") is None
    (tmp_path / "empty").mkdir()
    assert features.resolve_help_root(tmp_path / "empty") is None
    pages = tmp_path / "Cisco Packet Tracer 9.0.0" / "help" / "default"
    pages.mkdir(parents=True)
    (pages / "index.html").write_text(PAGE, encoding="utf-8")
    assert features.resolve_help_root(pages) == pages
    assert features.resolve_help_root(tmp_path / "Cisco Packet Tracer 9.0.0") == pages
    flat = tmp_path / "flat"
    flat.mkdir()
    (flat / "index.htm").write_text(PAGE, encoding="utf-8")
    assert features.resolve_help_root(flat) == flat


def test_main_writes_the_inventory_or_says_why_not(tmp_path, capsys):
    out = tmp_path / "out" / "features.json"
    assert features.main(["--help-root", str(tmp_path / "nowhere"), "--out", str(out)]) == 2
    assert "help folder not found" in capsys.readouterr().err
    pages = _help_root(tmp_path)
    install = pages.parents[1]  # the install folder is accepted too
    assert features.main(["--help-root", str(install), "--out", str(out)]) == 0
    assert out.read_text(encoding="utf-8") == features.format_json(
        features.build_inventory(pages)) + "\n"
    assert "pages: 3 parsed, 4 skipped, 1 unparsed" in capsys.readouterr().out
