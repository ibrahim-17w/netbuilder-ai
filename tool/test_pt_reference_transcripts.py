"""The Packet Tracer transcript builder: command plan and terminal text in, CLI fixtures out."""
from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

import pytest

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "pt_reference_transcripts", _here / "pt_reference_transcripts.py")
transcripts = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = transcripts
_spec.loader.exec_module(transcripts)


# --- reading the terminal text ---------------------------------------------


@pytest.mark.parametrize("line, expected", [
    ("R1>", ("user", "")),
    ("R1>enable", ("user", "enable")),
    ("R1# show ip interface brief", ("privileged", "show ip interface brief")),
    ("R1#     show   version", ("privileged", "show   version")),
    ("R1(config)#  interface FastEthernet0/1", ("global", "interface FastEthernet0/1")),
    ("R1(config-if)#?", ("interface", "?")),
    ("R1(config-router)#  ", ("router", "")),
    ("R1(config-line)#exec-timeout 5 0", ("line", "exec-timeout 5 0")),
    ("R1(dhcp-config)#x", ("dhcp-config", "x")),
])
def test_ios_prompt_line_gives_the_mode_and_the_command(line, expected):
    assert transcripts.prompt_of(line, "R1", "ios") == expected


def test_output_that_starts_like_the_device_name_is_not_a_prompt():
    assert transcripts.prompt_of("Readonly ROMMON initialized", "R1", "ios") is None
    assert transcripts.prompt_of("R1 con0 is now available", "R1", "ios") is None
    assert transcripts.prompt_of("SW1#show clock", "R1", "ios") is None  # another device
    assert transcripts.prompt_of("  R1#show clock", "R1", "ios") is None  # indented output


def test_pc_prompt_line():
    assert transcripts.prompt_of("C:\\>ipconfig /all", "PC1", "command-prompt") == (
        "command-prompt", "ipconfig /all")
    assert transcripts.prompt_of("Cisco Packet Tracer PC Command Line 1.0", "PC1", "command-prompt") is None


@pytest.mark.parametrize("before, command, after", [
    ([], "enable", ["enable"]),
    (["enable"], "enable", ["enable"]),
    (["enable", "configure terminal"], "disable", []),
    (["enable"], "configure terminal", ["enable", "configure terminal"]),
    (["enable", "configure terminal"], "interface FastEthernet0/0",
     ["enable", "configure terminal", "interface FastEthernet0/0"]),
    (["enable", "configure terminal"], "router ospf 1",
     ["enable", "configure terminal", "router ospf 1"]),
    (["enable", "configure terminal", "router ospf 1"], "network 10.0.0.0 0.0.0.3 area 0",
     ["enable", "configure terminal", "router ospf 1"]),
    (["enable", "configure terminal", "router ospf 1"], "exit", ["enable", "configure terminal"]),
    (["enable", "configure terminal", "router ospf 1"], "end", ["enable"]),
    (["enable"], "exit", ["enable"]),  # the path never gets shorter than enable
    ([], "show version", []),
])
def test_the_mode_path_follows_the_commands(before, command, after):
    assert transcripts.advance(before, command) == after


@pytest.mark.parametrize("command, mode, kind", [
    ("show ip ?", "privileged", "help"), ("?", "global", "help"),
    ("show interfaces status", "privileged", "show"), ("show", "privileged", "show"),
    ("show ip bogus", "privileged", "show"),
    ("ping 192.168.10.10", "privileged", "exec"), ("traceroute 192.168.20.10", "privileged", "exec"),
    ("sh", "privileged", "exec"), ("xyzzy", "privileged", "exec"),  # what PT answers is the point
    ("arp -a", "command-prompt", "exec"), ("ipconfig /all", "command-prompt", "exec"),
    ("enable", "user", "config"), ("disable", "privileged", "config"),
    ("configure terminal", "privileged", "config"),
    ("interface FastEthernet0/0", "global", "config"), ("end", "global", "config"),
])
def test_command_kind(command, mode, kind):
    assert transcripts.kind_of(command, mode) == kind


ROUTER = """Press RETURN to get started!


R1>enable
R1# show clock
*1:11:18.804 UTC Mon Mar 1 1993
R1#show ip interface brief
Interface              IP-Address      OK? Method Status                Protocol
FastEthernet0/0        192.168.10.1    YES manual up                    up

R1# show ip ?
  access-lists  List access lists

R1# show ip
% Incomplete command.

R1# configure terminal
R1(config)# hostname R1

R1(config)# end
R1#

%SYS-5-CONFIG_I: Configured from console by console

R1# ping 192.168.99.99
Type escape sequence to abort.
.....
Success rate is 0 percent (0/5)

R1#
"""


def test_a_router_transcript_is_cut_into_entries():
    entries = transcripts.parse(ROUTER, "R1", "ios")
    # `at` reaches the mode the command was typed in, so it is the path from
    # before the command, not from after it.
    assert [(e["kind"], e["mode"], tuple(e["at"]), e["command"]) for e in entries] == [
        ("config", "user", (), "enable"),
        ("show", "privileged", ("enable",), "show clock"),
        ("show", "privileged", ("enable",), "show ip interface brief"),
        ("help", "privileged", ("enable",), "show ip ?"),
        ("show", "privileged", ("enable",), "show ip"),
        ("config", "privileged", ("enable",), "configure terminal"),
        ("config", "global", ("enable", "configure terminal"), "hostname R1"),
        ("config", "global", ("enable", "configure terminal"), "end"),
        ("exec", "privileged", ("enable",), "ping 192.168.99.99"),
    ]
    by_command = {e["command"]: e["lines"] for e in entries}
    assert by_command["show clock"] == ["*1:11:18.804 UTC Mon Mar 1 1993"]
    # The blank line between an output and the next prompt is a separator.
    assert by_command["show ip interface brief"] == [
        "Interface              IP-Address      OK? Method Status                Protocol",
        "FastEthernet0/0        192.168.10.1    YES manual up                    up"]
    # Enter after a help listing runs the partial command, and Packet Tracer says so.
    assert by_command["show ip ?"] == ["  access-lists  List access lists"]
    assert by_command["show ip"] == ["% Incomplete command."]
    # A log line printed after the prompt belongs to the command still finishing.
    assert by_command["end"] == ["", "%SYS-5-CONFIG_I: Configured from console by console"]
    assert by_command["ping 192.168.99.99"] == [
        "Type escape sequence to abort.", ".....", "Success rate is 0 percent (0/5)"]


def test_a_pc_transcript_has_one_mode_and_no_mode_path():
    text = "Cisco Packet Tracer PC Command Line 1.0\nC:\\>ipconfig /all\n   IPv4 Address....................: 192.168.10.10\n\nC:\\>ping 192.168.10.1\nReply from 192.168.10.1: bytes=32 time<1ms TTL=255\n\nC:\\>"
    entries = transcripts.parse(text, "PC1", "command-prompt")
    assert [(e["kind"], e["mode"], e["at"], e["command"]) for e in entries] == [
        ("exec", "command-prompt", [], "ipconfig /all"),
        ("exec", "command-prompt", [], "ping 192.168.10.1")]
    assert entries[1]["lines"] == ["Reply from 192.168.10.1: bytes=32 time<1ms TTL=255"]


# --- choosing what the plan asked for --------------------------------------


def test_planned_commands_includes_the_line_a_help_listing_leaves_pending():
    batch = {"commands": ["enable", "show ip ?", "show running-config"]}
    assert transcripts.planned_commands({"batches": [batch]}) == {
        "enable", "show ip ?", "show ip", "show running-config"}


def test_select_keeps_planned_commands_once_each_and_drops_damaged_ones():
    entries = [
        {"kind": "show", "at": ["enable"], "mode": "privileged", "command": "how spanning-tree", "lines": ["% Unrecognized command"]},
        {"kind": "show", "at": ["enable"], "mode": "privileged", "command": "show vlan brief", "lines": ["one"]},
        {"kind": "show", "at": ["enable"], "mode": "privileged", "command": "show vlan brief", "lines": ["two"]},
        {"kind": "show", "at": [], "mode": "user", "command": "show vlan brief", "lines": ["three"]},
    ]
    kept = transcripts.select(entries, {"enable", "show vlan brief", "show spanning-tree"})
    # The same command in another mode is another entry: its prompt differs.
    assert [(e["mode"], e["lines"]) for e in kept] == [("privileged", ["one"]), ("user", ["three"])]


# --- the paste text ---------------------------------------------------------


def test_batch_text_wakes_the_console_spaces_each_command_and_pads_where_asked():
    batch = {"commands": ["enable", "show running-config", "show ?"], "pad": ["show running-config"]}
    text = transcripts.batch_text(batch)
    assert text == "\n enable\n show running-config\n" + " " * transcripts.PAD_SPACES + " show ?\n"


# --- the whole build --------------------------------------------------------


def _tree(root: Path) -> dict:
    plan = {
        "schema": 1, "topology": "demo",
        "devices": {
            "R1": {"deviceClass": "Router", "model": "2811", "image": "12.4(15)T1", "cli": "ios",
                   "raw": ["cli/raw/demo/R1.txt"],
                   "batches": [{"commands": ["enable", "show clock", "show ip ?", "show spanning-tree"]}]},
            "PC1": {"deviceClass": "Pc", "model": "PC-PT", "image": None, "cli": "command-prompt",
                    "raw": ["cli/raw/demo/PC1.txt"],
                    "batches": [{"commands": ["ipconfig /all"]}]},
        },
    }
    (root / "cli" / "raw" / "demo").mkdir(parents=True)
    (root / "cli" / "raw" / "demo" / "R1.txt").write_text(
        "System Bootstrap, Version 12.1(3r)T2\n\nR1>enable\nR1# show clock\n*1:11:18.804 UTC Mon Mar 1 1993\n"
        "R1#show ip ?\n  access-lists  List access lists\nR1# show ip\n% Incomplete command.\n"
        "R1#how spanning-tree\n% Unrecognized command\nR1#\n", encoding="utf-8")
    (root / "cli" / "raw" / "demo" / "PC1.txt").write_text(
        "Cisco Packet Tracer PC Command Line 1.0\nC:\\>ipconfig /all\n   IPv4 Address....................: 192.168.10.10\n\nC:\\>",
        encoding="utf-8")
    return plan


def test_build_writes_one_fixture_per_device(tmp_path):
    root = tmp_path / "pt_reference"
    summaries = transcripts.build(_tree(root), root, root / "cli")
    assert [(s["device"], s["entries"], s["dropped"]) for s in summaries] == [("R1", 4, 1), ("PC1", 1, 0)]
    router = json.loads((root / "cli" / "demo" / "R1.json").read_text(encoding="utf-8"))
    assert router == {
        "schema": 1, "topology": "demo", "device": "R1", "deviceClass": "Router",
        "model": "2811", "image": "12.4(15)T1",
        "entries": [
            {"kind": "config", "at": [], "mode": "user", "command": "enable", "lines": []},
            {"kind": "show", "at": ["enable"], "mode": "privileged", "command": "show clock",
             "lines": ["*1:11:18.804 UTC Mon Mar 1 1993"]},
            {"kind": "help", "at": ["enable"], "mode": "privileged", "command": "show ip ?",
             "lines": ["  access-lists  List access lists"]},
            {"kind": "show", "at": ["enable"], "mode": "privileged", "command": "show ip",
             "lines": ["% Incomplete command."]},
        ]}
    pc = json.loads((root / "cli" / "demo" / "PC1.json").read_text(encoding="utf-8"))
    assert pc["entries"] == [{"kind": "exec", "at": [], "mode": "command-prompt",
                              "command": "ipconfig /all",
                              "lines": ["   IPv4 Address....................: 192.168.10.10"]}]
    assert pc["image"] is None


def test_build_refuses_a_device_whose_transcript_holds_no_planned_command(tmp_path):
    root = tmp_path / "pt_reference"
    plan = _tree(root)
    (root / "cli" / "raw" / "demo" / "PC1.txt").write_text("Cisco Packet Tracer PC Command Line 1.0\nC:\\>", encoding="utf-8")
    with pytest.raises(SystemExit, match="PC1: no planned command"):
        transcripts.build(plan, root, root / "cli")


def test_load_plan_rejects_another_schema_and_a_missing_file(tmp_path):
    plan_file = tmp_path / "plan.json"
    plan_file.write_text(json.dumps({"schema": 2}), encoding="utf-8")
    with pytest.raises(SystemExit, match="unsupported capture plan schema 2"):
        transcripts.load_plan(plan_file)
    with pytest.raises(SystemExit, match="could not read the capture plan"):
        transcripts.load_plan(tmp_path / "missing.json")


def test_main_batch_and_build(tmp_path, capsys):
    root = tmp_path / "pt_reference"
    plan = _tree(root)
    plan.update({"purpose": "test"})
    plan_file = root / "cli" / "capture-plan.json"
    plan_file.write_text(json.dumps(plan), encoding="utf-8")
    out = tmp_path / "batch.txt"
    with pytest.raises(SystemExit, match="no single batch 'nope'"):
        transcripts.main(["batch", "--plan", str(plan_file), "--device", "R1", "--batch", "nope", "--out", str(out)])
    with pytest.raises(SystemExit, match="'SW9' is not in the capture plan"):
        transcripts.main(["batch", "--plan", str(plan_file), "--device", "SW9", "--batch", "1", "--out", str(out)])
    assert transcripts.main(["batch", "--plan", str(plan_file), "--device", "R1", "--batch", "1", "--out", str(out)]) == 0
    assert out.read_text(encoding="utf-8") == "\n enable\n show clock\n show ip ?\n show spanning-tree\n"
    assert transcripts.main(["build", "--plan", str(plan_file), "--root", str(root), "--out", str(root / "cli")]) == 0
    assert "R1: 4 entries" in capsys.readouterr().out
