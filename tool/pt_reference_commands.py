"""Packet Tracer's bundled command reference in, a JSON command inventory out.

Packet Tracer ships one HTML page per device platform and IOS image under
``help/default/commandReference``.  Each page is a sequence of mode headings
("User EXEC Mode", ...) and under every heading a nested list tree of command
syntax: ``show`` > ``ip`` > ``interface brief``.  This tool reads those trees
structurally and flattens each root-to-leaf path into one command string, so
parity with Packet Tracer can be measured against a recorded inventory instead
of argued from memory.

Only command names, mode names and argument syntax are extracted; the help
pages themselves are not redistributed.

Usage::

    python tool/pt_reference_commands.py [--help-root PATH] [--out PATH]
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from dataclasses import dataclass
from html.parser import HTMLParser
from pathlib import Path

SCHEMA = 1
PRODUCT = "Cisco Packet Tracer"
VERSION = "9.0.0"
SOURCE_PATH = "help/default/commandReference"
SOURCE_NOTE = (
    "Derived from Packet Tracer's bundled local command reference for parity "
    "testing. Command names, modes and argument syntax only; the help pages "
    "themselves are not redistributed.")

DEFAULT_HELP_ROOT = Path(
    r"C:\Program Files\Cisco Packet Tracer 9.0.0\help\default")
REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = (REPO_ROOT / "test" / "fixtures" / "pt_reference"
               / "inventory" / "commands.json")


class HelpRootMissing(Exception):
    """The help folder to read from does not exist."""


class ReferenceFormatError(Exception):
    """A help page does not have the structure this tool models."""


@dataclass
class Mode:
    """One mode heading's section of a page, commands in page order."""

    name: str
    commands: list[str]
    # Items that held a second alternative after their nested list: the page
    # left out a ``</li>``.  Read as a sibling, and counted so it stays visible.
    unclosed: int = 0


# --- reading the HTML into a tree ------------------------------------------

# Elements that never have an end tag.
_VOID = frozenset({
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
    "meta", "param", "source", "wbr"})
# Elements whose content is never command text.
_OPAQUE = frozenset({"style", "script"})
# A <li> only ends early at its own list, never across a nested one.
_LIST = ("ul", "ol")
# Closing tags the pages are allowed to leave out; a browser supplies these.
# Inline formatting and the document wrappers are here because they cannot
# change where a list item begins or ends (the real pages leave </a> and
# </strong> out on every command link).  List, table and division tags are
# not: one of those left open would nest the next mode inside the last.
_OPTIONAL_END = frozenset({
    "li", "p", "td", "th", "tr",
    "a", "b", "big", "code", "em", "font", "i", "nobr", "small", "span",
    "strong", "tt", "u",
    "html", "head", "body", "script", "style"})


class _Element:
    """One parsed element.  Text children are stored as plain ``str``."""

    __slots__ = ("tag", "classes", "children", "parent")

    def __init__(self, tag: str, classes: tuple[str, ...],
                 parent: "_Element | None") -> None:
        self.tag = tag
        self.classes = classes
        self.parent = parent
        self.children: list = []

    def elements(self) -> "list[_Element]":
        return [child for child in self.children
                if isinstance(child, _Element)]


class _TreeBuilder(HTMLParser):
    """Builds an element tree, supplying the ``</li>`` tags the pages omit.

    The pages close most ``<li>`` implicitly: a following ``<li>`` or the
    parent's ``</ul>`` ends the previous one, exactly as a browser reads it.
    So the tree is rebuilt from the parser's start and end events rather than
    trusting any closing tag to be present.  Anything left open is counted, so
    the caller can refuse a page that is sloppier than the model allows.
    """

    def __init__(self, file: str) -> None:
        super().__init__(convert_charrefs=True)
        self.file = file
        self.root = _Element("#document", (), None)
        self._stack = [self.root]
        self.implicitly_closed: Counter[str] = Counter()
        self.stray_end_tags: Counter[str] = Counter()

    # -- events -------------------------------------------------------------

    def handle_starttag(self, tag: str, attrs: list) -> None:
        if tag in _VOID:
            if tag == "br":
                self._add_text(" ")  # a line break separates tokens
            return
        if tag == "li":
            self._end_implicitly("li", _LIST)
        elif tag == "p":
            self._end_implicitly("p", ())
        elif tag in ("td", "th"):
            self._end_implicitly("td", ())
            self._end_implicitly("th", ())
        elif tag == "tr":
            self._end_implicitly("td", ())
            self._end_implicitly("th", ())
            self._end_implicitly("tr", ())
        classes: tuple[str, ...] = ()
        for name, value in attrs:
            if name == "class" and value:
                classes = tuple(value.split())
        element = _Element(tag, classes, self._stack[-1])
        self._stack[-1].children.append(element)
        self._stack.append(element)

    def handle_startendtag(self, tag: str, attrs: list) -> None:
        # <br/> is one start event, not a start plus a stray end.
        self.handle_starttag(tag, attrs)

    def handle_endtag(self, tag: str) -> None:
        for index in range(len(self._stack) - 1, 0, -1):
            if self._stack[index].tag == tag:
                # Only what was still open inside it was closed implicitly;
                # the element the tag names was closed by the tag itself.
                for open_element in self._stack[index + 1:]:
                    self.implicitly_closed[open_element.tag] += 1
                del self._stack[index:]
                return
        self.stray_end_tags[tag] += 1

    def handle_data(self, data: str) -> None:
        if self._stack[-1].tag not in _OPAQUE:
            self._add_text(data)

    # -- helpers ------------------------------------------------------------

    def _add_text(self, text: str) -> None:
        children = self._stack[-1].children
        if children and isinstance(children[-1], str):
            children[-1] += text  # merge, so one run of text is one node
        else:
            children.append(text)

    def _end_implicitly(self, tag: str, boundaries: tuple[str, ...]) -> None:
        """Close an open ``tag`` if nothing but it and its content is open."""
        for index in range(len(self._stack) - 1, 0, -1):
            open_tag = self._stack[index].tag
            if open_tag in boundaries:
                return
            if open_tag == tag:
                for open_element in self._stack[index:]:
                    self.implicitly_closed[open_element.tag] += 1
                del self._stack[index:]
                return


def _collapse(text: str) -> str:
    """Runs of whitespace become one space; nothing else is touched."""
    return " ".join(text.split())


def _texts(element: _Element):
    for child in element.children:
        if isinstance(child, str):
            yield child
        else:
            yield from _texts(child)


def _text_of(element: _Element) -> str:
    return _collapse("".join(_texts(element)))


def _document_order(element: _Element):
    yield element
    for child in element.elements():
        yield from _document_order(child)


def _sibling_after(element: _Element) -> "_Element | None":
    siblings = element.parent.children
    for follower in siblings[siblings.index(element) + 1:]:
        if isinstance(follower, _Element):
            return follower
    return None


# --- one page into modes ---------------------------------------------------

def _check_slop(builder: _TreeBuilder) -> None:
    """Refuse a page left open in ways the model does not account for."""
    file = builder.file
    unclosed = {tag: count for tag, count in builder.implicitly_closed.items()
                if tag not in _OPTIONAL_END}
    if unclosed:
        detail = ", ".join(f"<{tag}> x{count}"
                           for tag, count in sorted(unclosed.items()))
        raise ReferenceFormatError(
            f"{file}: elements closed only by a later tag: {detail}")
    if builder.stray_end_tags:
        detail = ", ".join(f"</{tag}> x{count}" for tag, count
                           in sorted(builder.stray_end_tags.items()))
        raise ReferenceFormatError(f"{file}: end tags with no open element: "
                                   f"{detail}")
    if len(builder._stack) > 1:
        raise ReferenceFormatError(
            f"{file}: <{builder._stack[-1].tag}> still open at end of page")


def _check_wrapper(heading: _Element, tree: _Element, file: str) -> None:
    """The heading and its tree must be wrapped the way every page does:
    ``<div><p class="MainHeading2">`` followed by
    ``<table class="IOStable"><tr><td class="TDpadded"><ul class="tree">``."""
    name = _text_of(heading)
    where = f"{file}: mode {name!r}"
    if not name:
        raise ReferenceFormatError(f"{file}: a mode heading has no text")
    box = heading.parent
    if box.tag != "div" or box.elements() != [heading]:
        raise ReferenceFormatError(
            f"{where}: heading is not the only element in its <div>")
    table = _sibling_after(box)
    if (table is None or table.tag != "table"
            or "IOStable" not in table.classes):
        raise ReferenceFormatError(
            f"{where}: no <table class=\"IOStable\"> follows the heading")
    rows = table.elements()
    if len(rows) != 1 or rows[0].tag != "tr" or len(rows[0].elements()) != 1:
        raise ReferenceFormatError(
            f"{where}: expected one <tr> with one cell in the table")
    cell = rows[0].elements()[0]
    if cell.tag != "td" or "TDpadded" not in cell.classes:
        raise ReferenceFormatError(
            f"{where}: expected <td class=\"TDpadded\">, found <{cell.tag}>")
    if cell.elements() != [tree] or tree.parent is not cell:
        raise ReferenceFormatError(
            f"{where}: the command tree is not the only element in the cell")


def _items(list_element: _Element, where: str) -> "list[_Element]":
    """The ``<li>`` children of a ``<ul>``; anything else is a bad page."""
    items = []
    for child in list_element.children:
        if isinstance(child, str):
            if child.strip():
                raise ReferenceFormatError(
                    f"{where}: text {child.strip()!r} sits inside <ul> "
                    f"outside any <li>")
        elif child.tag == "li":
            items.append(child)
        else:
            raise ReferenceFormatError(
                f"{where}: <ul> contains <{child.tag}>; expected only <li>")
    return items


def _split(item: _Element, where: str, top: bool) -> "list[tuple[str, _Element | None]]":
    """An item's segments: its own tokens and, for each, the nested list that
    follows them, if any.

    Most items are one segment: ``text`` or ``text<ul>...</ul>``.  A few pages
    leave out a ``</li>`` and hold two alternatives in one item
    (``FastEthernet<0-3><ul>...</ul> <0-9>/<0-28>/<0-4294967295><ul>...</ul>``).
    Text after a nested list therefore starts a second segment, read as the
    sibling the missing tag meant it to be.
    """
    segments: "list[tuple[str, _Element | None]]" = []
    parts: list[str] = []
    nested: "_Element | None" = None
    elements = item.elements()
    for child in item.children:
        if isinstance(child, str):
            if nested is not None and child.strip():
                segments.append((_collapse("".join(parts)), nested))
                parts, nested = [], None
            parts.append(child)
        elif child.tag == "ul":
            if nested is not None:
                raise ReferenceFormatError(
                    f"{where}: an item holds two nested <ul> in a row")
            nested = child
        elif top:
            parts.append(_text_of(child))
        else:
            raise ReferenceFormatError(
                f"{where}: <{child.tag}> inside a nested item; expected "
                f"text and at most one <ul>")
    if top:
        # Every top-level item is <li class="toplevel"><a><strong>keyword
        # </strong></a> [arguments].  Anything else is a different layout.
        anchors = [child for child in elements if child.tag != "ul"]
        if "toplevel" not in item.classes or len(anchors) != 1 \
                or anchors[0].tag != "a":
            raise ReferenceFormatError(
                f"{where}: top-level item is not <li class=\"toplevel\"> "
                f"with one <a>")
        strongs = anchors[0].elements()
        if len(strongs) != 1 or strongs[0].tag != "strong" \
                or not _text_of(strongs[0]):
            raise ReferenceFormatError(
                f"{where}: the <a> of a top-level item does not hold exactly "
                f"one non-empty <strong>")
    segments.append((_collapse("".join(parts)), nested))
    return segments


def _collect(item: _Element, prefix: "list[str]", commands: list[str],
             where: str, top: bool = False) -> int:
    """Flatten one item: every path from the command keyword down to a leaf
    that has no nested list is one command, ancestors first.  Returns how many
    items inside it held a second alternative (see ``_split``)."""
    segments = _split(item, where, top)
    unclosed = int(len(segments) > 1)
    for own, nested in segments:
        if not own:
            raise ReferenceFormatError(f"{where}: an item has no text")
        path = [*prefix, own]
        if nested is None:
            commands.append(" ".join(path))
            continue
        for child in _items(nested, where):
            unclosed += _collect(child, path, commands, where)
    return unclosed


def _extract_modes(root: _Element, file: str) -> "list[Mode]":
    # Headings and their trees must alternate, so no heading is left without
    # a tree and no tree belongs to an unlabelled mode.
    marks = [("heading", element) if element.tag == "p" else ("tree", element)
             for element in _document_order(root)
             if (element.tag == "p" and "MainHeading2" in element.classes)
             or (element.tag == "ul" and "tree" in element.classes)]
    if not marks:
        raise ReferenceFormatError(
            f"{file}: no mode heading (p.MainHeading2) found")
    modes = []
    for index in range(0, len(marks), 2):
        if index + 1 == len(marks) or marks[index][0] != "heading" \
                or marks[index + 1][0] != "tree":
            raise ReferenceFormatError(
                f"{file}: mode headings and command trees do not alternate "
                f"at mark {index} of {len(marks)}")
        heading, tree = marks[index][1], marks[index + 1][1]
        _check_wrapper(heading, tree, file)
        where = f"{file}: mode {_text_of(heading)!r}"
        commands: list[str] = []
        unclosed = 0
        for item in _items(tree, where):
            unclosed += _collect(item, [], commands, where, top=True)
        modes.append(Mode(_text_of(heading), commands, unclosed))
    return modes


def parse_page_text(html: str, file: str) -> "list[Mode]":
    """Parse one command-reference page into its mode sections, in page
    order.  Raises ``ReferenceFormatError``, naming the file, for a page that
    does not fit the model."""
    builder = _TreeBuilder(file)
    builder.feed(html)
    builder.close()
    _check_slop(builder)
    return _extract_modes(builder.root, file)


def parse_page(path: Path) -> "list[Mode]":
    return parse_page_text(_read_page(path), path.name)


# --- the inventory ---------------------------------------------------------

def split_reference_id(stem: str) -> "tuple[str, str]":
    """``2900_universal_security_uc_15.1`` gives ``2900`` and
    ``universal_security_uc_15.1``: verbatim, split at the first underscore.
    A stem with no underscore is all platform and has an empty image."""
    platform, _, image = stem.partition("_")
    return platform, image


def _reference(path: Path, modes: "list[Mode]") -> "dict":
    """One page as a reference entry.

    A page may repeat a mode heading with different content (2960 pages list
    "Port Channel Interface Mode" twice).  A mode is known by its name, so the
    sections are concatenated in page order under that one name rather than
    emitted as two entries a name lookup would only half see.  Commands are
    neither sorted nor deduplicated.
    """
    stem = path.stem
    platform, image = split_reference_id(stem)
    merged: "list[list]" = []
    position: "dict[str, int]" = {}
    for mode in modes:
        if mode.name in position:
            merged[position[mode.name]][1].extend(mode.commands)
        else:
            position[mode.name] = len(merged)
            merged.append([mode.name, list(mode.commands)])
    return {
        "id": stem,
        "file": path.name,
        "sourceKind": "commandReference",
        "platform": platform,
        "image": image,
        "modes": [{"name": name, "commands": commands}
                  for name, commands in merged],
        "commandCount": sum(len(commands) for _, commands in merged),
        "unclosedItems": sum(mode.unclosed for mode in modes),
    }


def _page_files(page_dir: Path) -> "list[Path]":
    # Sorted by name, so the output is the same on every machine.
    return sorted((path for path in page_dir.iterdir()
                   if path.is_file() and path.suffix.lower() == ".html"),
                  key=lambda path: path.name)


def _read_page(path: Path) -> str:
    return path.read_bytes().decode("utf-8")


def build_inventory(help_root: Path) -> "dict":
    """Read every command-reference page under ``help_root`` into the
    inventory document."""
    page_dir = _locate_command_reference(help_root)
    files = _page_files(page_dir)
    if not files:
        raise HelpRootMissing(f"no command-reference pages (*.html) in "
                              f"{page_dir}")
    references = [_reference(path, parse_page(path)) for path in files]

    # The same command is listed on page after page (about 40 listings for
    # every distinct command), so each distinct command is written once and
    # every mode holds indexes into that list instead of the text again.
    commands = sorted({command for reference in references
                       for mode in reference["modes"]
                       for command in mode["commands"]})
    position = {command: number for number, command in enumerate(commands)}
    mode_names: "list[str]" = []
    named: "set[str]" = set()
    for reference in references:
        for mode in reference["modes"]:
            if mode["name"] not in named:
                named.add(mode["name"])
                mode_names.append(mode["name"])  # first appearance order
            mode["commands"] = [position[command]
                                for command in mode["commands"]]
    return {
        "schema": SCHEMA,
        "source": {
            "product": PRODUCT,
            "version": _detect_version(page_dir),
            "path": SOURCE_PATH,
            "note": SOURCE_NOTE,
        },
        "layout": ("commands lists every distinct command once, sorted. A "
                   "mode's commands are indexes into that list, in page "
                   "order."),
        "commands": commands,
        "references": references,
        "modeNames": mode_names,
        "totalCommands": sum(r["commandCount"] for r in references),
        "uniqueCommands": len(commands),
    }


def _locate_command_reference(help_root: Path) -> Path:
    """The help root is Packet Tracer's ``help/default`` folder; passing the
    install folder itself is accepted too."""
    if help_root.name.lower() == "commandreference" and help_root.is_dir():
        return help_root
    for candidate in (help_root / "commandReference",
                      help_root / "help" / "default" / "commandReference"):
        if candidate.is_dir():
            return candidate
    raise HelpRootMissing(
        f"help folder not found: {help_root} (expected a folder containing "
        f"commandReference/, such as help/default)")


def _detect_version(page_dir: Path) -> str:
    """The version in the install folder's name when it is there, so a
    regenerated fixture cannot claim 9.0.0 about another release."""
    for ancestor in list(page_dir.parents)[:4]:
        match = re.fullmatch(r"Cisco Packet Tracer (.+)", ancestor.name)
        if match:
            return match.group(1).strip()
    return VERSION


def _write_inventory(inventory: "dict", out: Path) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    # Compact: the document is a third of a million indexes, and indenting
    # every one of them makes a 20 MB file out of a 2 MB one.
    with open(out, "w", encoding="utf-8", newline="\n") as handle:
        json.dump(inventory, handle, ensure_ascii=False, separators=(",", ":"))
        handle.write("\n")


def main(argv: "list[str] | None" = None) -> int:
    parser = argparse.ArgumentParser(
        description="Derive the Packet Tracer command inventory from the "
                    "command reference Packet Tracer installs locally.")
    parser.add_argument(
        "--help-root", type=Path, default=DEFAULT_HELP_ROOT, metavar="PATH",
        help="Packet Tracer's help/default folder (default: %(default)s)")
    parser.add_argument(
        "--out", type=Path, default=DEFAULT_OUT, metavar="PATH",
        help="JSON file to write (default: %(default)s)")
    args = parser.parse_args(argv)

    try:
        inventory = build_inventory(args.help_root)
    except HelpRootMissing as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    except ReferenceFormatError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1

    # Nothing is written until every page has parsed.
    _write_inventory(inventory, args.out)
    print(f"parsed {len(inventory['references'])} command-reference "
          f"page(s)")
    print(f"wrote {inventory['totalCommands']} commands "
          f"({inventory['uniqueCommands']} unique) for "
          f"{len(inventory['modeNames'])} mode names -> {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
