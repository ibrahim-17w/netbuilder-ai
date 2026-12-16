#!/usr/bin/env python3
"""Turn the Packet Tracer command capture into CLI fixtures.

The capture itself is recorded in two places under
test/fixtures/pt_reference/cli/:

  capture-plan.json   the commands entered per device, in order, and the
                      transcript file(s) they appear in
  raw/<topology>/*.txt  the terminal text, exactly as Packet Tracer showed it

This tool connects them.

    python tool/pt_reference_transcripts.py batch --device R1 --batch identity --out batch.txt
    python tool/pt_reference_transcripts.py build

`batch` writes the text that was put on the clipboard for one batch of the
plan (Packet Tracer's own Paste button carried it into the CLI), so a capture
can be repeated.

`build` cuts each transcript into entries - one per command line, with the
lines Packet Tracer printed under it - and writes cli/<topology>/<device>.json.
An entry's `at` lists the commands that bring a fresh session to the mode the
command was typed in; that is what the parity harness replays. Only commands
named in the plan are kept: a paste that arrived damaged ("how spanning-tree")
is real Packet Tracer behaviour, but it is not a command anybody asked for.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ROOT = ROOT / "test" / "fixtures" / "pt_reference"
PAD_SPACES = 120

IOS_PROMPT = re.compile(
    r"^(?P<host>[A-Za-z0-9][A-Za-z0-9_.-]{0,47})"
    r"(?P<config>\([A-Za-z0-9_-]*\))?\s*(?P<level>[>#])\s*(?P<command>.*?)\s*$")
PC_PROMPT = re.compile(r"^C:\\>(?P<command>.*?)\s*$")
CONFIG_MODES = {"config": "global", "config-if": "interface",
                "config-router": "router", "config-line": "line"}
SUBMODE_KEYWORDS = ("interface", "router", "line", "vlan")
# Typed at a user or a privileged prompt, these change the mode instead of
# printing, so a replay has to treat them like configuration.
MODE_CHANGERS = ("enable", "disable", "configure")
EXEC_MODES = ("user", "privileged", "command-prompt")


def prompt_of(line: str, device: str, cli: str) -> tuple[str, str] | None:
    """(mode, command) when `line` is this device's prompt, else None."""
    if cli == "command-prompt":
        match = PC_PROMPT.match(line)
        return ("command-prompt", match.group("command")) if match else None
    match = IOS_PROMPT.match(line)
    if not match or match.group("host") != device:
        return None
    config = (match.group("config") or "")[1:-1]
    if not config:
        return ("user", match.group("command")) if match.group("level") == ">" \
            else ("privileged", match.group("command"))
    return CONFIG_MODES.get(config, config), match.group("command")


def advance(path: list[str], command: str) -> list[str]:
    """The commands that lead to the mode `command` leaves the device in."""
    words = command.split()
    first = words[0] if words else ""
    if first == "enable":
        return ["enable"]
    if first == "disable":
        return []
    if command == "configure terminal":
        return ["enable", "configure terminal"]
    if first in SUBMODE_KEYWORDS and len(path) >= 2:
        return path + [command]
    if first == "exit":
        return path[:-1] if len(path) > 1 else path
    if first == "end":
        return ["enable"]
    return path


def kind_of(command: str, mode: str = "") -> str:
    """help, show, exec or config, for a command typed in `mode`."""
    if command.endswith("?"):
        return "help"
    first = command.split()[0] if command.split() else ""
    if first == "show":
        return "show"
    if mode in EXEC_MODES and first not in MODE_CHANGERS:
        # This includes a rejected command such as "xyzzy": what Packet Tracer
        # answers to it is exactly what the parity gate replays.
        return "exec"
    return "config"


def parse(text: str, device: str, cli: str) -> list[dict]:
    """Cut one transcript into entries, in order."""
    entries: list[dict] = []
    path: list[str] = []
    sink: list[str] | None = None
    for line in text.split("\n"):
        prompt = prompt_of(line, device, cli)
        if prompt is None:
            if sink is not None:
                sink.append(line)
            continue
        mode, command = prompt
        if not command:
            # A bare prompt. Whatever is printed after it belongs to a command
            # that is still finishing (an asynchronous log line), so it goes
            # onto the entry before.
            sink = entries[-1]["lines"] if entries else None
            continue
        if entries:
            strip_trailing_blanks(entries[-1]["lines"])
        # `at` is the path up to the mode the command is typed in; moving the
        # device is what the command itself does.
        entries.append({"kind": kind_of(command, mode), "at": list(path), "mode": mode,
                        "command": command, "lines": []})
        if cli != "command-prompt":
            path = advance(path, command)
        sink = entries[-1]["lines"]
    if entries:
        strip_trailing_blanks(entries[-1]["lines"])
    return entries


def strip_trailing_blanks(lines: list[str]) -> None:
    while lines and not lines[-1].strip():
        lines.pop()


def planned_commands(spec: dict) -> set[str]:
    """Every command the plan names, plus a help command without its '?' (the
    line Packet Tracer re-displays and runs when Enter follows a help listing)."""
    planned = set()
    for batch in spec["batches"]:
        for command in batch["commands"]:
            planned.add(command.strip())
            if command.strip().endswith("?"):
                planned.add(command.strip()[:-1].strip())
    return planned


def select(entries: list[dict], planned: set[str]) -> list[dict]:
    """Planned commands only, first occurrence of each."""
    kept, seen = [], set()
    for entry in entries:
        if entry["command"] not in planned:
            continue
        key = (entry["kind"], tuple(entry["at"]), entry["mode"], entry["command"])
        if key in seen:
            continue
        seen.add(key)
        kept.append(entry)
    return kept


def batch_text(batch: dict) -> str:
    """The clipboard text for one batch of the plan."""
    pads = set(batch.get("pad", []))
    out = ["\n"]
    for command in batch["commands"]:
        out.append(" " + command.strip() + "\n" + " " * (PAD_SPACES if command.strip() in pads else 0))
    return "".join(out)


def build(plan: dict, root: Path, out_dir: Path) -> list[dict]:
    """Write cli/<topology>/<device>.json for every device; return summaries."""
    summaries = []
    for device, spec in plan["devices"].items():
        entries: list[dict] = []
        for name in spec["raw"]:
            entries += parse((root / name).read_text(encoding="utf-8"), device, spec["cli"])
        kept = select(entries, planned_commands(spec))
        if not kept:
            sys.exit(f"{device}: no planned command found in its transcripts")
        capture = {
            "schema": 1, "topology": plan["topology"], "device": device,
            "deviceClass": spec["deviceClass"], "model": spec["model"],
            "image": spec.get("image"), "entries": kept,
        }
        target = out_dir / plan["topology"] / f"{device}.json"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(capture, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        kinds: dict[str, int] = {}
        for entry in kept:
            kinds[entry["kind"]] = kinds.get(entry["kind"], 0) + 1
        summaries.append({"device": device, "entries": len(kept),
                          "dropped": len(entries) - len(kept), "byKind": kinds})
    return summaries


def load_plan(path: Path) -> dict:
    try:
        plan = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        sys.exit(f"could not read the capture plan {path}: {error}")
    if plan.get("schema") != 1:
        sys.exit(f"{path}: unsupported capture plan schema {plan.get('schema')!r}")
    return plan


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)
    batch = commands.add_parser("batch", help="clipboard text for one batch of the plan")
    batch.add_argument("--plan", type=Path, default=DEFAULT_ROOT / "cli" / "capture-plan.json")
    batch.add_argument("--device", required=True)
    batch.add_argument("--batch", required=True, help="batch name, or its number from 1")
    batch.add_argument("--out", type=Path, required=True)
    build_parser = commands.add_parser("build", help="write the CLI fixtures from the transcripts")
    build_parser.add_argument("--plan", type=Path, default=DEFAULT_ROOT / "cli" / "capture-plan.json")
    build_parser.add_argument("--root", type=Path, default=DEFAULT_ROOT,
                              help="folder the plan's transcript paths are relative to")
    build_parser.add_argument("--out", type=Path, default=DEFAULT_ROOT / "cli")
    args = parser.parse_args(argv)
    plan = load_plan(args.plan)
    if args.command == "batch":
        spec = plan["devices"].get(args.device)
        if spec is None:
            sys.exit(f"{args.device!r} is not in the capture plan")
        found = [item for item in spec["batches"]
                 if item.get("name") == args.batch
                 or str(spec["batches"].index(item) + 1) == args.batch]
        if len(found) != 1:
            sys.exit(f"{args.device!r} has no single batch {args.batch!r}")
        args.out.write_text(batch_text(found[0]), encoding="utf-8", newline="")
        print(f"wrote {args.out}: {len(found[0]['commands'])} commands")
        return 0
    for summary in build(plan, args.root, args.out):
        print(f"{summary['device']}: {summary['entries']} entries "
              f"({', '.join(f'{n} {kind}' for kind, n in sorted(summary['byKind'].items()))}); "
              f"{summary['dropped']} unplanned command lines left out")
    return 0


if __name__ == "__main__":
    sys.exit(main())
