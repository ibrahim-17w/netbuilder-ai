"""The Packet Tracer command inventory tool: help pages in, modes and commands out."""
from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

import pytest

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "pt_reference_commands", _here / "pt_reference_commands.py")
commands_tool = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = commands_tool
_spec.loader.exec_module(commands_tool)


def _section(heading: str, tree: str) -> str:
    """A mode section, wrapped the way every command-reference page wraps it."""
    return ('<div tabindex="0"><p class="MainHeading2">' + heading + '</p>\n'
            '</div><table class="IOStable"><tr><td class="TDpadded"><ul class="tree">\n'
            + tree + '</ul></td></tr></table>\n')


# Modelled on 2800_advip_12.4.html: most </li> are left out, the page starts
# with an empty "Logout Mode", and the second "show" item holds two
# alternatives because a </li> is missing between them.
PAGE = """<!DOCTYPE html>
<html><head><title>demo</title><style>li { margin: 0 }</style></head><body>
""" + _section("Logout Mode", "\n") + _section("User EXEC Mode", """
<li class="toplevel"><a href="#"><strong>disable</strong></a></li>
<li class="toplevel"><a href="#"><strong>ping</strong></a><ul><li>WORD
<li>ip WORD</ul></li>
<li class="toplevel"><a href="#"><strong>show</strong></a><ul><li>arp
<li>ip<ul><li>interface brief
<li>route</ul>
<li>version</ul></li>
""") + _section("Privileged EXEC Mode", """
<li class="toplevel"><a href="#"><strong>configure</strong></a><ul><li>terminal</ul></li>
<li class="toplevel"><a href="#"><strong>show</strong></a> interfaces<ul><li>FastEthernet&lt;0-3&gt;<ul><li>status
<li>trunk</ul> &lt;0-9&gt;/&lt;0-28&gt;/&lt;0-4294967295&gt;<ul><li>status
</ul></ul></li>
<li class="toplevel"><a href="#"><strong>show</strong></a> running-config</li>
""") + "</body></html>\n"

USER_COMMANDS = ["disable", "ping WORD", "ping ip WORD", "show arp",
                 "show ip interface brief", "show ip route", "show version"]
PRIVILEGED_COMMANDS = [
    "configure terminal",
    "show interfaces FastEthernet<0-3> status",
    "show interfaces FastEthernet<0-3> trunk",
    "show interfaces <0-9>/<0-28>/<0-4294967295> status",
]


# --- one page ---------------------------------------------------------------


def test_a_page_is_cut_into_modes_with_flattened_commands():
    modes = commands_tool.parse_page_text(PAGE, "demo.html")
    assert [(mode.name, mode.unclosed) for mode in modes] == [
        ("Logout Mode", 0), ("User EXEC Mode", 0), ("Privileged EXEC Mode", 1)]
    assert modes[0].commands == []
    assert modes[1].commands == USER_COMMANDS
    # Ancestors first, a leaf without a nested list is the end of one command.
    assert modes[2].commands == PRIVILEGED_COMMANDS + ["show running-config"]


def _tree(body: str) -> str:
    return "<html><body>" + body + "</body></html>"


def test_a_heading_and_its_tree_must_alternate():
    with pytest.raises(commands_tool.ReferenceFormatError, match="no mode heading"):
        commands_tool.parse_page_text(_tree("<p>nothing here</p>"), "a.html")
    with pytest.raises(commands_tool.ReferenceFormatError, match="do not alternate"):
        commands_tool.parse_page_text(
            _tree('<div><p class="MainHeading2">User EXEC Mode</p></div>'), "a.html")


@pytest.mark.parametrize("inside, message", [
    ("oops", "sits inside <ul> outside any <li>"),
    ("<li>show version</li>", "top-level item is not"),
    ("<div></div>", "contains <div>"),
])
def test_a_tree_with_something_else_in_it_is_refused(inside, message):
    page = _tree(_section("User EXEC Mode", inside))
    with pytest.raises(commands_tool.ReferenceFormatError, match=message) as refused:
        commands_tool.parse_page_text(page, "a.html")
    assert str(refused.value).startswith("a.html: mode 'User EXEC Mode': ")


def test_a_page_left_open_or_with_a_stray_end_tag_is_refused():
    open_list = ('<div tabindex="0"><p class="MainHeading2">User EXEC Mode</p></div>'
                 '<table class="IOStable"><tr><td class="TDpadded"><ul class="tree">'
                 '<li class="toplevel"><a href="#"><strong>show</strong></a>')
    # </body> supplies the ends the page left out, and says so.
    with pytest.raises(commands_tool.ReferenceFormatError, match="closed only by a later tag: "
                       "<table> x1, <ul> x1"):
        commands_tool.parse_page_text(_tree(open_list), "a.html")
    # Nothing at all closes them.
    with pytest.raises(commands_tool.ReferenceFormatError, match="still open at end of page"):
        commands_tool.parse_page_text("<html><body>" + open_list, "a.html")
    with pytest.raises(commands_tool.ReferenceFormatError,
                       match="end tags with no open element: </li> x1"):
        commands_tool.parse_page_text(_tree(_section("User EXEC Mode", "</li>")), "a.html")


def test_a_heading_whose_tree_is_wrapped_differently_is_refused():
    # The tree in a <div> instead of the padded table cell.
    page = _tree('<div tabindex="0"><p class="MainHeading2">User EXEC Mode</p></div>'
                 '<div><ul class="tree"></ul></div>')
    with pytest.raises(commands_tool.ReferenceFormatError,
                       match='no <table class="IOStable"> follows the heading'):
        commands_tool.parse_page_text(page, "a.html")


@pytest.mark.parametrize("stem, expected", [
    ("2900_universal_security_uc_15.1", ("2900", "universal_security_uc_15.1")),
    ("2800_advip_12.4", ("2800", "advip_12.4")),
    ("generic", ("generic", "")),
])
def test_a_reference_id_splits_at_the_first_underscore(stem, expected):
    assert commands_tool.split_reference_id(stem) == expected


# --- the whole folder -------------------------------------------------------


SECOND_PAGE = _tree(
    _section("User EXEC Mode", '<li class="toplevel"><a href="#"><strong>show</strong></a> version</li>\n')
    + _section("Privileged EXEC Mode", '<li class="toplevel"><a href="#"><strong>ping</strong></a> WORD</li>\n')
    + _section("Privileged EXEC Mode", '<li class="toplevel"><a href="#"><strong>show</strong></a> clock</li>\n'))


def _help_root(root: Path) -> Path:
    """A Packet Tracer install folder with two command-reference pages in it."""
    pages = root / "Cisco Packet Tracer 9.9.9" / "help" / "default" / "commandReference"
    pages.mkdir(parents=True)
    (pages / "demo_advip_12.4.html").write_text(PAGE, encoding="utf-8")
    (pages / "other.html").write_text(SECOND_PAGE, encoding="utf-8")
    (pages / "notes.txt").write_text("not a page", encoding="utf-8")
    return root / "Cisco Packet Tracer 9.9.9"


def _decoded(inventory: dict, reference: dict) -> dict[str, list[str]]:
    """A reference's modes with their commands read back from the index list."""
    return {mode["name"]: [inventory["commands"][index] for index in mode["commands"]]
            for mode in reference["modes"]}


def test_the_inventory_lists_each_command_once_and_indexes_it(tmp_path):
    inventory = commands_tool.build_inventory(_help_root(tmp_path))
    assert inventory["schema"] == 1
    assert inventory["source"]["version"] == "9.9.9"  # read from the install folder's name
    assert inventory["commands"] == sorted(set(inventory["commands"]))
    assert len(inventory["commands"]) == inventory["uniqueCommands"] == 13
    assert inventory["totalCommands"] == 15  # listings, so repeats count
    assert inventory["modeNames"] == ["Logout Mode", "User EXEC Mode", "Privileged EXEC Mode"]

    demo, other = inventory["references"]
    assert (demo["id"], demo["file"], demo["platform"], demo["image"]) == (
        "demo_advip_12.4", "demo_advip_12.4.html", "demo", "advip_12.4")
    assert demo["commandCount"] == 12 and demo["unclosedItems"] == 1
    assert _decoded(inventory, demo) == {
        "Logout Mode": [], "User EXEC Mode": USER_COMMANDS,
        "Privileged EXEC Mode": PRIVILEGED_COMMANDS + ["show running-config"]}
    # A heading that appears twice on a page is one mode, its sections concatenated.
    assert (other["platform"], other["image"], other["commandCount"]) == ("other", "", 3)
    assert _decoded(inventory, other) == {
        "User EXEC Mode": ["show version"], "Privileged EXEC Mode": ["ping WORD", "show clock"]}


def test_a_folder_without_pages_or_without_the_folder_at_all(tmp_path):
    with pytest.raises(commands_tool.HelpRootMissing, match="help folder not found"):
        commands_tool.build_inventory(tmp_path / "nowhere")
    (tmp_path / "commandReference").mkdir()
    with pytest.raises(commands_tool.HelpRootMissing, match="no command-reference pages"):
        commands_tool.build_inventory(tmp_path / "commandReference")


def test_one_bad_page_stops_the_whole_inventory_and_writes_nothing(tmp_path):
    pages = _help_root(tmp_path) / "help" / "default" / "commandReference"
    (pages / "aaa_broken.html").write_text("<html><body><p>no modes</p></body></html>", encoding="utf-8")
    with pytest.raises(commands_tool.ReferenceFormatError, match="aaa_broken.html: no mode heading"):
        commands_tool.build_inventory(pages)

    out = tmp_path / "out" / "commands.json"
    assert commands_tool.main(["--help-root", str(pages), "--out", str(out)]) == 1
    assert not out.exists()  # nothing is written until every page has parsed
    assert commands_tool.main(["--help-root", str(tmp_path / "nowhere"), "--out", str(out)]) == 2


def test_main_writes_compact_json_that_loads_back(tmp_path, capsys):
    root = _help_root(tmp_path)
    out = tmp_path / "out" / "commands.json"
    assert commands_tool.main(["--help-root", str(root), "--out", str(out)]) == 0
    # A third of a million indexes make an indented file ten times too big.
    text = out.read_text(encoding="utf-8")
    assert text.count("\n") == 1 and '"commands":["configure terminal",' in text
    assert json.loads(text)["uniqueCommands"] == 13
    assert "parsed 2 command-reference page(s)" in capsys.readouterr().out
    # The pages folder itself is accepted too.
    again = tmp_path / "again.json"
    assert commands_tool.main(["--help-root", str(root / "help" / "default"),
                               "--out", str(again)]) == 0
    assert again.read_bytes() == out.read_bytes()
