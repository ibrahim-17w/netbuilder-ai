#!/usr/bin/env python3
"""Derive Packet Tracer's feature inventory from its bundled local help.

Reads the HTML pages that ship with a Cisco Packet Tracer install
(``help/default``) and writes one JSON fixture,
``test/fixtures/pt_reference/inventory/features.json``, so the NetBuilder
workspace can be checked against what Packet Tracer actually has instead of
against opinion.

What is kept is names and data: headings, list-item labels, table rows,
figure captions, menu paths, option and button labels, the keyboard shortcut
table and the documented constants.  Explanatory paragraphs stay behind.  The
fixture records what exists and what it is called; it does not redistribute
the help text, and no help HTML or image is copied.

How items are found (all by structure, with ``html.parser.HTMLParser``):

* headings   ``p.MainHeading1..4`` and ``h1``-``h6``.  A paragraph that is
             nothing but bold text counts as an unnumbered heading.
* tables     data tables become ``table-row`` items (first cell = label, the
             rest = detail).  The keyboard shortcut table becomes ``shortcut``
             items, a grid of pictures gives the pictures' names.  Tip boxes
             and one-column layout tables are not tables.
* lists      list items, split into label and detail at a leading ``Term: rest``.
* captions   ``alt`` text of a figure that stands on its own.
* labels     emphasised runs (``<strong>``) in running text are the names the
             help itself calls out.  A run followed by a qualifier such as
             "tab", "button" or "option" is typed by it (so is the rest of a
             list that ends in one: ``A, B, and C tabs``), ``A > B > C`` chains
             are menu paths, and a run followed by a colon opens a labelled
             description.
* limits     short sentences that state what the simulator does not support,
             model or implement (and, the other way round, what it does) are
             kept as documented limitations.  That is the only text cue.

Model pages (``model_layer*.htm``, ``model_misc.htm``) explain how processes
behave, so there only the headings (which behaviour is modelled), the
supported/not-supported statements and plain name lists are kept.  Their
step-by-step algorithm lists are explanation and are left out.

Every entry of the help folder ends in exactly one of three lists: ``pages``
(parsed), ``skipped`` (not content: redirect stubs, the viewer's navigation
and search, scripts, stylesheets, pictures, the CLI command reference that
``tool/pt_reference_commands.py`` inventories) and ``unparsed`` (a content
page that yielded no named item, with the reason).  Labels that repeat on most
pages, or that make up most of one page, are treated as navigation
boilerplate: they are dropped from the items and reported under
``boilerplate``.

Usage:
    python tool/pt_reference_features.py
    python tool/pt_reference_features.py --help-root "D:/Packet Tracer 9.0.0"
    python tool/pt_reference_features.py --out some/where/features.json

``--help-root`` accepts the install folder or its ``help/default`` folder.
Exit codes: 0 on success, 2 when the help folder is missing, when a page
cannot be read, or when the output cannot be written.  The output has no
timestamp, so re-running against the same help gives the same bytes.
"""
from __future__ import annotations

import argparse
import codecs
import json
import math
import os
import re
import sys
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_HELP_ROOT = Path("C:/Program Files/Cisco Packet Tracer 9.0.0")
DEFAULT_OUT = REPO_ROOT / "test" / "fixtures" / "pt_reference" / "inventory" / "features.json"

SCHEMA = 1
PRODUCT = "Cisco Packet Tracer"
SOURCE_NOTE = ("Derived from Packet Tracer's bundled local help for parity "
               "testing: headings, labels, table data and shortcut names "
               "only, not the help text itself. The help pages are not "
               "redistributed.")
KINDS = ("heading", "shortcut", "menu", "tool", "tab", "setting", "label",
         "table-row", "caption")

# A label on at least half of the parsed pages (and on at least five) is
# viewer navigation, as is a label that makes up half of one page's items.
BOILERPLATE_PAGE_SHARE = 0.5
BOILERPLATE_MIN_PAGES = 5
BOILERPLATE_REPEATS = 5
BOILERPLATE_DOMINANCE = 0.5

# Length caps.  Past these a run of text is an explanation, not a name.
LABEL_MAX = 160        # list-item labels, first cells
DETAIL_MAX = 100       # the text kept after a "Term:" label
CELL_MAX = 160         # table cells kept in a table-row's detail
TERM_MAX = 80          # emphasised runs harvested from prose

MODEL_PAGE = re.compile(r"^model_(?:layer\d\w*|misc)\.html?$", re.I)
CLI_REFERENCE = re.compile(r"^CLI_.*\.html?$", re.I)
# Pages whose data tables are also stored verbatim, under tables[key].
VERBATIM_TABLES = {
    "timeconstants.htm": "timeConstants",
    "portconstants.htm": "portConstants",
    "mode_simulation_pducolor.htm": "pduStatusColors",
}

_AREAS = (
    ("introduction", "Introduction, login and getting started",
     r"^(?:about2|intro|whatsNew|gettingStarted|usesForPT|myFirstPTLab|login"
     r"|systemRequirements|support)\.html?$"),
    ("navigation-menus", "Interface overview, menus and navigation",
     r"^(?:interfaceOverview|workspaceBasics|workspaceViewport)\.html?$"),
    ("preferences", "Settings and preferences",
     r"^(?:preferences|fontPreference)\.html?$"),
    ("keyboard-shortcuts", "Keyboard shortcuts",
     r"^keyboardShortcuts\.html?$"),
    ("accessibility", "Accessibility",
     r"^(?:AccessibilityBasics|screenreader_basics|tab_Navigation"
     r"|high_Contrast|large_Interface|WebEngineViewsAccessibility"
     r"|workspace_physical_accessibility)\.html?$"),
    ("logical-workspace", "Logical workspace",
     r"^(?:workspace_logical.*|workspacelist)\.html?$"),
    ("physical-workspace", "Physical workspace",
     r"^workspace_physical(?:_(?!accessibility).*)?\.html?$"),
    ("mode-realtime", "Operating modes: realtime",
     r"^(?:operatingModes|mode_realtime)\.html?$"),
    ("mode-simulation", "Operating modes: simulation",
     r"^mode_simulation.*\.html?$"),
    ("modeling", "Simulation models: overview", r"^modeling\.html?$"),
    ("model-layer1", "Simulation model: layer 1", r"^model_layer1\.html?$"),
    ("model-layer2", "Simulation model: layer 2", r"^model_layer2\.html?$"),
    ("model-layer3-ip", "Simulation model: layer 3 IP",
     r"^model_layer3IP\.html?$"),
    ("model-layer3-routing", "Simulation model: layer 3 routing",
     r"^model_layer3Routing\.html?$"),
    ("model-layer4", "Simulation model: layer 4", r"^model_layer4\.html?$"),
    ("model-layer5", "Simulation model: layer 5", r"^model_layer5\.html?$"),
    ("model-layer7", "Simulation model: layer 7", r"^model_layer7\.html?$"),
    ("model-misc", "Simulation model: other models",
     r"^model_misc\.html?$"),
    ("constants-time", "Time constants", r"^timeConstants\.html?$"),
    ("constants-ports", "Known ports", r"^portConstants\.html?$"),
    ("connections", "Connections and links", r"^connectionsLinks\.html?$"),
    ("devices", "Devices and modules", r"^devicesAndModules.*\.html?$"),
    ("device-windows", "Device windows: general",
     r"^configuringDevices\.html?$"),
    ("device-routers", "Device windows: routers",
     r"^(?:config_routers|config_PT8200)\.html?$"),
    ("device-switches", "Device windows: switches",
     r"^(?:config_switches|config_IE2000)\.html?$"),
    ("device-security", "Device windows: security appliances (ASA, ISA)",
     r"^(?:config_asa|config_isa)\.html?$"),
    ("device-home-routers", "Device windows: home routers",
     r"^(?:config_wrt300n|GUI_wrt300n|config_HomeRouter|GUI_HomeRouter)"
     r"\.html?$"),
    ("device-meraki", "Device windows: Meraki devices",
     r"^config_MerakiDevices\.html?$"),
    ("device-end-devices", "Device windows: PCs and laptops",
     r"^config_PCs\.html?$"),
    ("device-servers", "Device windows: servers",
     r"^(?:config_servers|config_DataHistorian)\.html?$"),
    ("device-network-controllers", "Device windows: network controllers",
     r"^config_NetworkControllers\.html?$"),
    ("device-clouds", "Device windows: clouds", r"^config_clouds\.html?$"),
    ("device-wlcs", "Device windows: wireless LAN controllers",
     r"^config_WLCs\.html?$"),
    ("device-cyber-observer", "Device windows: cyber observers",
     r"^config_CyberObserver\.html?$"),
    ("device-plc", "Device windows: programmable logic controllers",
     r"^config_PLC\.html?$"),
    ("device-others", "Device windows: other devices",
     r"^config_others\.html?$"),
    ("environment", "Environment", r"^environment\.html?$"),
    ("activity-wizard", "Activity wizard",
     r"^(?:activityWizard.*|shapetest)\.html?$"),
    ("multiuser", "Multiuser", r"^multiuser\.html?$"),
    ("iot", "Internet of Things", r"^iot.*\.html?$"),
    ("programming-scripting", "Programming and script modules",
     r"^(?:programming.*|scriptModules.*)\.html?$"),
    ("industrial-ot", "Industrial and operational technology",
     r"^(?:industrial_.*|ot.*)\.html?$"),
    ("ipc-api", "IPC and API", r"^(?:ipc|IpcAPI|NetconRestAPI).*\.html?$"),
)
_MISC_AREA = ("files-misc", "Sample files, translation, FAQ and legal pages")


def area_for(file_name: str) -> str:
    for area_id, _title, pattern in _AREAS:
        if re.match(pattern, file_name, re.I):
            return area_id
    return _MISC_AREA[0]


# --------------------------------------------------------------------------
# Text helpers
# --------------------------------------------------------------------------

_SENTENCE_SPLIT = re.compile(r"(?<=[.!?])[\"”’)]?\s+(?=[\"“‘(]?[A-Z0-9])")


def _norm(text: str) -> str:
    """Collapse all whitespace (nbsp and line breaks included) to single spaces."""
    return " ".join(text.replace("\xa0", " ").split())


def _squash(text: str) -> str:
    """Collapse whitespace inside one run but keep a single edge space."""
    return re.sub(r"\s+", " ", text.replace("\xa0", " "))


def _first_sentence(text: str) -> str:
    return _SENTENCE_SPLIT.split(text.strip(), maxsplit=1)[0].strip()


def _clip(text: str, limit: int) -> str:
    text = _norm(text)
    if len(text) <= limit:
        return text
    first = _first_sentence(text)
    if 0 < len(first) <= limit:
        return first
    return text[:limit - 1].rstrip() + "…"


def _short(text: str) -> str:
    """The qualifying text after a label, when it is short; else nothing."""
    return _clip_or_empty(text, DETAIL_MAX)


def _clip_or_empty(text: str, limit: int) -> str:
    text = _norm(text)
    if len(text) <= limit:
        return text
    first = _first_sentence(text)
    return first if len(first) <= limit else ""


def _terms(runs) -> tuple[str, list]:
    """Plain text of a run list plus the emphasised spans in it.

    A span is ``[start, end, weight]`` into the plain text: weight 2 is
    ``<strong>/<b>``, weight 1 ``<em>/<i>/<u>``.  Adjacent spans of the same
    weight with nothing but space between them are one term, because the help
    often splits a single label across several tags.
    """
    pieces, spans, pos = [], [], 0
    for text, weight in runs:
        text = _squash(text)
        if pieces and text.startswith(" ") and pieces[-1].endswith(" "):
            text = text[1:]
        if not text:
            continue
        if weight and text.strip():
            spans.append([pos, pos + len(text), weight])
        pieces.append(text)
        pos += len(text)
    plain = "".join(pieces)
    merged = []
    for span in spans:
        if (merged and span[2] == merged[-1][2]
                and not plain[merged[-1][1]:span[0]].strip()):
            merged[-1][1] = span[1]
        else:
            merged.append(span)
    terms = []
    for start, end, weight in merged:
        while start < end and plain[start] == " ":
            start += 1
        while end > start and plain[end - 1] == " ":
            end -= 1
        terms.append((start, end, weight))
    return plain, terms


def _lines(runs) -> list:
    """Split a run list at ``<br>`` into ``(plain text, terms)`` per line."""
    lines, current = [], []
    for text, weight in runs:
        for index, part in enumerate(text.split("\n")):
            if index:
                lines.append(current)
                current = []
            if part:
                current.append((part, weight))
    lines.append(current)
    out = []
    for line in lines:
        plain, terms = _terms(line)
        if plain.strip():
            out.append((plain, terms))
    return out


# --------------------------------------------------------------------------
# Key combinations, qualifiers, menu paths
# --------------------------------------------------------------------------

_MODIFIERS = frozenset("ctrl control cmd command alt option shift fn opt "
                       "super win windows".split())
_NAMED_KEYS = frozenset("esc escape enter return tab space spacebar delete "
                        "del backspace insert home end arrow arrows break "
                        "pause up down left right pgup pgdn".split())
_KEY_NAME = re.compile(
    r"^(?:[a-z0-9]|f\d{1,2}|esc|escape|enter|return|tab|space|spacebar|delete"
    r"|del|backspace|insert|ins|home|end|pgup|pgdn|page ?up|page ?down"
    r"|(?:up|down|left|right)(?: arrows?)?|arrows?|break|pause|caps ?lock"
    r"|plus|minus|equal|=|-|\+|`|~)$", re.I)


def _is_key(text: str) -> bool:
    """True for a key combination: ``Ctrl + Break``, ``'ctrl+F6'``, ``Cmd+R(Mac)``."""
    text = re.sub(r"\([^)]*\)", "", text)
    text = text.strip().strip("'\"“”‘’").strip()
    if not text or len(text) > 24:
        return False
    alternatives = [part.strip() for part in text.split("/")]
    if not all(alternatives):
        return False
    for alternative in alternatives:
        tokens = [token.strip() for token in alternative.split("+")]
        if len(tokens) > 1:
            tokens = [token for token in tokens if token]
        if not tokens:
            return False
        for token in tokens:
            if token.lower() in _MODIFIERS:
                continue
            if not _KEY_NAME.match(token):
                return False
            if len(tokens) == 1 and (token.lower() not in _NAMED_KEYS
                                     or not token[:1].isupper()):
                return False      # a bare letter is a key only in the table
    return True


def _qualifiers(kind, canonical, *words):
    return {word: (kind, canonical) for word in words}


# The word right after an emphasised name says what it is.
_QUALIFIERS = {
    **_qualifiers("tab", "tab", "tab", "tabs", "sub-tab", "sub-tabs"),
    **_qualifiers("tab", "panel", "panel", "panels", "sub-panel",
                  "sub-panels", "subpanel", "pane", "panes"),
    **_qualifiers("menu", "menu", "menu", "menus", "submenu", "submenus"),
    **_qualifiers("tool", "tool", "tool", "tools"),
    **_qualifiers("setting", "setting", "setting", "settings", "option",
                  "options", "feature", "features", "parameter", "parameters",
                  "property", "properties", "preference", "preferences",
                  "attribute", "attributes", "configuration"),
    **_qualifiers("setting", "field", "field", "fields"),
    **_qualifiers("setting", "checkbox", "checkbox", "checkboxes"),
    **_qualifiers("setting", "slider", "slider", "sliders"),
    **_qualifiers("setting", "drop-down", "drop-down", "drop-downs",
                  "dropdown", "combobox"),
    **_qualifiers("label", "button", "button", "buttons"),
    **_qualifiers("label", "icon", "icon", "icons"),
    **_qualifiers("label", "dialog", "dialog", "dialogs", "dialogue",
                  "dialogues"),
    **_qualifiers("label", "window", "window", "windows"),
    **_qualifiers("label", "list", "list", "lists"),
    **_qualifiers("label", "box", "box", "boxes"),
    **_qualifiers("label", "bar", "bar", "bars"),
    **_qualifiers("label", "toolbar", "toolbar", "toolbars"),
    **_qualifiers("label", "link", "link", "links"),
    **_qualifiers("label", "utility", "utility", "utilities"),
    **_qualifiers("label", "wizard", "wizard"),
    **_qualifiers("label", "page", "page", "pages"),
    **_qualifiers("label", "mode", "mode", "modes"),
    **_qualifiers("label", "state", "state", "states"),
    **_qualifiers("label", "view", "view", "views"),
    **_qualifiers("label", "column", "column", "columns"),
    **_qualifiers("label", "table", "table", "tables"),
    **_qualifiers("label", "command", "command", "commands"),
    **_qualifiers("label", "tree", "tree", "trees"),
    **_qualifiers("label", "item", "item", "items"),
    **_qualifiers("label", "key", "key", "keys"),
    **_qualifiers("label", "folder", "folder", "folders", "directory",
                  "directories"),
    **_qualifiers("label", "file", "file", "files"),
    **_qualifiers("label", "service", "service", "services"),
    **_qualifiers("label", "protocol", "protocol", "protocols"),
    **_qualifiers("label", "application", "application", "applications",
                  "app", "apps"),
    **_qualifiers("label", "device", "device", "devices"),
    **_qualifiers("label", "module", "module", "modules"),
    **_qualifiers("label", "port", "port", "ports"),
    **_qualifiers("label", "message", "message", "messages"),
    **_qualifiers("label", "filter", "filter", "filters"),
    **_qualifiers("label", "rule", "rule", "rules"),
    **_qualifiers("label", "entry", "entry", "entries"),
    **_qualifiers("label", "node", "node", "nodes"),
    **_qualifiers("label", "server", "server", "servers"),
    **_qualifiers("label", "section", "section", "sections"),
    **_qualifiers("label", "area", "area", "areas"),
    **_qualifiers("label", "group", "group", "groups"),
    **_qualifiers("label", "category", "category", "categories"),
    **_qualifiers("label", "level", "level", "levels"),
}
# The menu bar's own menus, as interfaceOverview.htm names them.
_TOP_MENUS = frozenset("file edit options view tools extensions window help"
                      .split())
# In a section about settings, an unqualified emphasised name is a setting.
_SETTINGS_SECTION = re.compile(
    r"\b(settings|preferences|profile|configuration|setup|options)\b", re.I)
# "Interface tab" written inside the emphasised run.
_TRAILING_QUALIFIER = re.compile(
    r"^(.{2,}?)\s+(tab|tabs|panel|menu|button|icon|dialog|window|list|box|"
    r"option|options|setting|settings|feature|field|tool|utility|link|bar|"
    r"view|page|wizard|checkbox|slider)$", re.I)
_LIST_GAP = re.compile(r"^[\s,;&/]*(?:and|or)?[\s,;&/]*$")     # "A, B, and C"
_PATH_GAP = re.compile(r"^\s*(?:-{1,2}>|={1,2}>|→|➔|»|>)\s*$")  # "A > B"
_SLASH_PATH = re.compile(r"^[\w .]+/[\w .]+(?:\([\w .]+\))?$")  # "Mac/Win X"
_IN_MENU = re.compile(
    r"^\s*(?:item|option|command|entry)\s+(?:in|from|on|under)\s+(?:the\s+)?"
    r"([A-Za-z][A-Za-z0-9 &'/-]{1,40}?)\s+(?:context\s+)?menu\b")
_MENUS = "File|Edit|Options|View|Tools|Extensions|Window|Help"
_MENU_PATH = re.compile(
    rf"\b({_MENUS})\s*(?:--?>|>|→|➔|»|\|)\s*"
    r"([A-Z][A-Za-z0-9&/' .-]*?)(?=[.,;:)\"]|\s+(?:menu|item|dialog|option|to)\b|$)")
_MENU_NAME = re.compile(rf"\b({_MENUS})\s+[Mm]enu\b")
_BUTTON_NAME = re.compile(
    r"\b([A-Z][A-Za-z0-9/+&-]*(?: (?:[A-Z][A-Za-z0-9/+&-]*|of|and|for|the))*?)"
    r" button\b")


def _classify(label: str, word: str, section) -> tuple[str, str]:
    """``(kind, detail)`` of an emphasised name followed by ``word``."""
    entry = _QUALIFIERS.get(word)
    if entry and word not in ("key", "keys"):
        return entry
    if _is_key(label):
        return "shortcut", ("key" if word in ("key", "keys") else "")
    if entry:
        return entry
    if label.lower() in _TOP_MENUS:
        return "menu", ""
    if section and _SETTINGS_SECTION.search(section):
        return "setting", ""
    return "label", ""


def _next_word(text: str) -> str:
    match = re.match(r"[\s)\]\"'”’]*([A-Za-z][A-Za-z-]*)", text)
    return match.group(1).lower() if match else ""


def _clean_label(text: str) -> str:
    text = _norm(text).strip("*").strip()
    text = text.strip("'\"“”‘’").strip()
    text = re.sub(r"[\s:;,.'\"“”]+$", "", text).strip()
    if len(text) > TERM_MAX or not re.search(r"[A-Za-z0-9]", text):
        return ""
    if len(text) == 1 and text.lower() not in _NAMED_KEYS:
        return ""          # a lone bold letter ("A <-> B") is not a name
    return text


# --------------------------------------------------------------------------
# Supported / not supported
# --------------------------------------------------------------------------

_LIMITATION = re.compile(
    r"\b(?:not|never)\s+(?:currently\s+)?(?:supported|implemented|"
    r"model(?:ed|led)|simulated|available)\b"
    r"|\bunsupported\b"
    r"|\b(?:does|do|did|will)\s+not\s+(?:currently\s+)?(?:support|implement|"
    r"model|simulate)\b"
    r"|\bmodels?\s+only\b|\bmodel(?:ed|led)\s+only\b|\bonly\s+certain\s+aspects\b"
    r"|\bis\s+the\s+only\b.*\bsupported\b|\bonly\s+the\s+following\b", re.I)
_SUPPORT = re.compile(
    r"\b(?:is|are)\s+(?:also\s+|currently\s+|now\s+)?(?:supported|"
    r"model(?:ed|led)|implemented|simulated)\b", re.I)
# A rule of an algorithm ("If ..., it drops the packet") is not a limitation.
_NOT_A_STATEMENT = re.compile(
    r"^(?:if|when|whenever|otherwise|else|then|unless|while|after|before"
    r"|once)\b", re.I)


def scope_statements(text: str) -> list:
    """Sentences that state what is supported/modelled or deliberately not.

    Returns ``(sentence, "support" | "limitation")`` pairs.  This is the one
    place where text, not structure, decides: the model pages say what they
    leave out in ordinary sentences inside ordinary lists.
    """
    found = []
    for sentence in _SENTENCE_SPLIT.split(text):
        sentence = _norm(sentence)
        if not sentence or len(sentence) > 200 or _NOT_A_STATEMENT.match(sentence):
            continue
        if _LIMITATION.search(sentence):
            found.append((sentence, "limitation"))
        elif _SUPPORT.search(sentence):
            found.append((sentence, "support"))
    return found


# --------------------------------------------------------------------------
# "Term: rest"
# --------------------------------------------------------------------------

_FUNCTION_TAIL = re.compile(
    r"(?:\b(?:the|a|an|that|of|in|on|under|from|to|for|with|by|and|or|click"
    r"|press|select|use|using|via|then|also)\b[\s:,]*)+$", re.I)
_COLON = re.compile(r"\s*:\s*")
_DASH = re.compile(r"\s+-\s+")
_PLAIN_LEAD = re.compile(r"^([^:]{2,60}?):\s+(\S.*)$", re.S)
_SENTENCE_END = re.compile(r"[.!?;]\s")


def _lead_label(prefix: str, term: str) -> str:
    """``'CBAC ' + 'Half-Open Session Multiplier'``; a lead-in like 'The' is dropped."""
    prefix = _FUNCTION_TAIL.sub("", prefix.strip())
    return _norm(f"{prefix} {term}" if len(prefix.split()) <= 3 else term)


def _split_lead(plain: str, terms):
    """``(label, rest)`` when the text opens with ``Term: rest``, else ``None``.

    The term may be emphasised (optionally preceded by a short plain prefix:
    ``CBAC <strong>Half-Open Session Multiplier</strong>: ...``) or plain
    (``Step 1: ...``).  A bare ``Q1:`` or ``A:`` is not a label, and neither
    is the conditional of an algorithm step (``If the port is not up:``).
    """
    if terms:
        start, end, weight = terms[0]
        prefix = plain[:start]
        if (weight >= 1 and len(prefix) <= 30 and not _SENTENCE_END.search(prefix)
                and plain[start:end].strip()):
            label = _lead_label(prefix, plain[start:end])
            match = _COLON.match(plain, end)
            if match is None and not prefix.strip() and weight == 2:
                match = _DASH.match(plain, end)        # "Term - description"
            if match is not None and label and len(label) <= TERM_MAX:
                return label, plain[match.end():]
    match = _PLAIN_LEAD.match(_norm(plain))
    if not match:
        return None
    label, rest = match.group(1).strip(), match.group(2).strip()
    if (len(label) > TERM_MAX or not re.search(r"[A-Za-z]", label)
            or (len(label) < 5 and " " not in label)      # "Q1:", "A:"
            or _NOT_A_STATEMENT.match(label)
            or label.lower().endswith(("http", "https")) or rest.startswith("//")):
        return None
    return label, rest


# --------------------------------------------------------------------------
# A light DOM
# --------------------------------------------------------------------------

class _Node:
    __slots__ = ("tag", "attrs", "children", "parent")

    def __init__(self, tag, attrs=None, parent=None):
        self.tag = tag
        self.attrs = attrs or {}
        self.children = []
        self.parent = parent

    def classes(self):
        return set((self.attrs.get("class") or "").lower().split())


_VOID_TAGS = frozenset("area base br col embed hr img input link meta param "
                       "source track wbr".split())
# Content that is never a name: scripts, styles, form controls, code listings.
_SKIPPED_TAGS = frozenset(
    "script style head title iframe frame frameset object embed applet audio "
    "video canvas svg map area noscript template select option optgroup input "
    "button textarea datalist".split())
_HEADING_TAGS = frozenset("h1 h2 h3 h4 h5 h6".split())
_NESTED = frozenset("ul ol table dl".split()) | _HEADING_TAGS
_BLOCK_TAGS = _NESTED | frozenset(
    "p pre div center blockquote hr form address section article main header "
    "footer nav aside fieldset li dt dd tr td th".split())
# Tags whose direct text is a paragraph of its own.
_CONTAINER_TAGS = _BLOCK_TAGS - _NESTED - {"p", "pre", "hr"} | {
    "html", "body", "legend", "caption", "figcaption", "details", "summary",
    "thead", "tbody", "tfoot", "#root"}
# Starting one of these ends an open paragraph, as in a browser.
_P_CLOSERS = _CONTAINER_TAGS | {"p"} | _NESTED
_STRAY_END = {("td", "th"): ("tr", "table"), "tr": ("table",),
              "li": ("ul", "ol"), "dt": ("dd",), "dd": ("dt",)}
_MAIN_HEADING = re.compile(r"^mainheading(\d)$")
_HEADING_CLASS = re.compile(r"\bmainheading(\d)\b")
_COLOR = re.compile(r"background-color\s*:\s*(#[0-9A-Fa-f]{3,8}|rgb\([^)]*\))",
                    re.I)


class _TreeBuilder(HTMLParser):
    """Builds a tolerant tree: the help pages leave ``li``, ``p``, ``td`` and
    ``tr`` tags unclosed all over the place, so a new one closes the open one,
    and a block tag closes an open paragraph, as a browser would."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = _Node("#root")
        self.cur = self.root
        self.title = ""
        self._title_depth = 0

    def _close(self, tags, barriers):
        node = self.cur
        while node is not None and node.tag not in barriers:
            if node.tag in tags:
                self.cur = node.parent
                return
            node = node.parent

    def handle_starttag(self, tag, attrs):
        tag = tag.lower()
        if tag in ("td", "th"):
            self._close(("td", "th"), ("tr", "table"))
        elif tag in ("tr", "thead", "tbody", "tfoot"):
            self._close(("td", "th", "tr"), ("table",))
        elif tag == "li":
            self._close(("li",), ("ul", "ol"))
        elif tag in ("dt", "dd"):
            self._close(("dt", "dd"), ("dl",))
        elif tag == "a":
            self._close(("a",), _P_CLOSERS)
        if tag in _P_CLOSERS:
            self._close(("p",), _P_CLOSERS)
        node = _Node(tag, {key: value or "" for key, value in attrs}, self.cur)
        self.cur.children.append(node)
        if tag == "title":
            self._title_depth += 1
        if tag not in _VOID_TAGS:
            self.cur = node

    def handle_endtag(self, tag):
        tag = tag.lower()
        if tag in _VOID_TAGS:
            return
        if tag == "title":
            self._title_depth -= 1
        node = self.cur
        while node is not None:
            if node.tag == tag:
                self.cur = node.parent
                return
            # A stray end tag is ignored: one for a cell or row stops at its
            # table, and one for an inline tag (an unclosed <span> two
            # paragraphs up) never reaches across a block boundary.
            if (node.tag in _STRAY_END.get(tag, ())
                    or (tag in ("p", "a") and node.tag in _CONTAINER_TAGS)
                    or (tag not in _BLOCK_TAGS and tag not in ("html", "body")
                        and node.tag in _P_CLOSERS)):
                return
            node = node.parent

    def handle_data(self, data):
        if self._title_depth:
            self.title += data
        elif data:
            self.cur.children.append(data)


def parse_tree(text: str) -> _Node:
    builder = _TreeBuilder()
    builder.feed(text)
    builder.close()
    return builder


def _alt(node) -> str:
    return _norm(node.attrs.get("alt") or "")


def _runs(node, out, weight, images):
    """Flatten inline content into ``(text, weight)`` runs."""
    for child in node.children:
        if isinstance(child, str):
            out.append((child, weight))
            continue
        tag = child.tag
        if tag in _SKIPPED_TAGS or tag == "pre":
            continue
        if tag == "br":
            out.append(("\n", weight))
        elif tag == "img":
            alt = _alt(child)
            if alt:
                images.append(alt)
        elif tag in ("strong", "b"):
            _runs(child, out, 2, images)
        elif tag in ("em", "i", "u", "cite", "dfn", "var"):
            _runs(child, out, max(weight, 1), images)
        elif tag in _BLOCK_TAGS:
            out.append(("\n", weight))
            _runs(child, out, weight, images)
            out.append(("\n", weight))
        else:
            _runs(child, out, weight, images)


def _text(node) -> str:
    out = []
    _runs(node, out, 0, [])
    return _norm("".join(piece for piece, _weight in out))


def _contains(node, tags) -> bool:
    for child in node.children:
        if isinstance(child, _Node):
            if child.tag in tags or child.tag not in _SKIPPED_TAGS and _contains(child, tags):
                return True
    return False


def _heading_level(node) -> int:
    for name in node.classes():
        match = _MAIN_HEADING.match(name)
        if match:
            return int(match.group(1))
    found = []

    def visit(current):
        for child in current.children:
            if isinstance(child, _Node):
                if child.tag == "p":
                    continue
                for name in child.classes():
                    match = _HEADING_CLASS.match(name)
                    if match:
                        found.append(int(match.group(1)))
                if not found:
                    visit(child)

    visit(node)
    return found[0] if found else 0


def _image_alts(node) -> list:
    alts = []

    def visit(current):
        for child in current.children:
            if isinstance(child, _Node) and child.tag not in _SKIPPED_TAGS:
                if child.tag == "img":
                    alt = _alt(child)
                    if alt:
                        alts.append(alt)
                elif child.tag != "table":
                    visit(child)

    visit(node)
    return alts


# --------------------------------------------------------------------------
# Blocks
# --------------------------------------------------------------------------
# ("h", level, text) | ("p", runs) | ("li", depth, runs, name_list) |
# ("img", alt) | ("table", node)

_NAME_LIST_LEAD = re.compile(r"\b(?:list of|following|these|supported)\b[^:]*:$",
                             re.I)


def _short_item(li) -> bool:
    return (not _contains(li, _NESTED | {"pre"})
            and len(_text(li)) <= 40)


def _list(list_node, depth, out, lead_in=""):
    children = [c for c in list_node.children if isinstance(c, _Node)]
    items = [c for c in children if c.tag == "li"]
    # "The list of supported FTP commands are:" followed by plain short names
    # is a name list, unlike the nested step lists around it.
    name_list = bool(items) and all(_short_item(li) for li in items) \
        and bool(_NAME_LIST_LEAD.search(_norm(lead_in)))
    for child in children:
        if child.tag == "li":
            _list_item(child, depth, out, name_list)
        else:
            _blocks(child, depth, out)


def _list_item(li, depth, out, name_list):
    runs = []

    def flush():
        if any(text.strip() for text, _weight in runs):
            out.append(("li", depth, tuple(runs), name_list))
            runs.clear()

    def take(node):
        for child in node.children:
            if isinstance(child, str):
                runs.append((child, 0))
            elif child.tag in _SKIPPED_TAGS or child.tag == "pre":
                continue
            elif child.tag in ("ul", "ol"):
                lead_in = _norm("".join(text for text, _w in runs))
                flush()
                _list(child, depth + 1, out, lead_in)
            elif child.tag in _NESTED:
                flush()
                _dispatch(child, depth, out)
            elif _contains(child, _NESTED):
                take(child)             # a wrapper around a nested list
            else:
                _runs(child, runs, 0, [])

    take(li)
    flush()


def _dispatch(node, depth, out):
    if node.tag == "table":
        out.append(("table", node))
    elif node.tag in _HEADING_TAGS:
        out.append(("h", int(node.tag[1]), _text(node)))
    elif node.tag == "dl":
        for child in node.children:
            if isinstance(child, _Node) and child.tag in ("dt", "dd"):
                runs = []
                _runs(child, runs, 0, [])
                out.append(("li", depth + (child.tag == "dd"), tuple(runs), False))
            elif isinstance(child, _Node):
                _blocks(child, depth, out)
    else:
        _blocks(node, depth, out)


def _blocks(container, depth, out):
    """The blocks of a container, in document order."""
    runs = []
    lead_in = [""]

    def flush():
        if any(text.strip() for text, _weight in runs):
            lead_in[0] = _norm("".join(text for text, _w in runs))
            out.append(("p", tuple(runs)))
        runs.clear()

    for child in container.children:
        if isinstance(child, str):
            runs.append((child, 0))
            continue
        tag = child.tag
        if tag in _SKIPPED_TAGS or tag in ("pre", "hr"):
            continue
        if tag == "img":
            flush()
            alt = _alt(child)
            if alt:
                out.append(("img", alt))
            continue
        if tag in _HEADING_TAGS:
            flush()
            lead_in[0] = _text(child)
            out.append(("h", int(tag[1]), lead_in[0]))
            continue
        if tag == "p":
            flush()
            level = _heading_level(child)
            text = _text(child)
            if level and text:
                lead_in[0] = text
                out.append(("h", level, text))
                continue
            for alt in _image_alts(child):
                out.append(("img", alt))
            if text:
                item_runs = []
                _runs(child, item_runs, 0, [])
                out.append(("p", tuple(item_runs)))
                lead_in[0] = text
            continue
        if tag in ("ul", "ol"):
            flush()
            _list(child, depth, out, lead_in[0])
            continue
        if tag == "table":
            flush()
            out.append(("table", child))
            continue
        if tag in _CONTAINER_TAGS or _contains(child, _BLOCK_TAGS):
            flush()
            _blocks(child, depth, out)
            continue
        _runs(child, runs, 0, [])
    flush()
    return out


# --------------------------------------------------------------------------
# Tables
# --------------------------------------------------------------------------

class _Cell:
    __slots__ = ("text", "header", "alts", "colour", "lines", "blocks")


def _colour(node) -> str:
    match = _COLOR.search(node.attrs.get("style") or "")
    if match:
        return match.group(1)
    if node.attrs.get("bgcolor"):
        return node.attrs["bgcolor"]
    found = []

    def visit(current):
        for child in current.children:
            if isinstance(child, _Node) and child.tag not in _SKIPPED_TAGS:
                match = _COLOR.search(child.attrs.get("style") or "")
                if match:
                    found.append(match.group(1))
                elif child.attrs.get("bgcolor"):
                    found.append(child.attrs["bgcolor"])
                else:
                    visit(child)

    visit(node)
    return found[0] if found else ""


def _make_cell(node) -> _Cell:
    cell = _Cell()
    runs, cell.alts = [], []
    _runs(node, runs, 0, cell.alts)
    cell.lines = _lines(runs)
    cell.text = "; ".join(plain for plain, _terms_ in cell.lines)
    cell.header = node.tag == "th"
    cell.colour = _colour(node) if not cell.text else ""
    cell.blocks = _contains(node, _NESTED | {"blockquote"})
    return cell


def _span(node, name) -> int:
    match = re.search(r"\d+", node.attrs.get(name) or "")
    return max(1, int(match.group(0))) if match else 1


def table_grid(table) -> list:
    """Rows of a table as a grid of ``_Cell`` (``None`` where a span covers)."""
    rows = []

    def visit(node):
        for child in node.children:
            if not isinstance(child, _Node) or child.tag in _SKIPPED_TAGS:
                continue
            if child.tag == "table":
                continue                      # a nested table is its own
            if child.tag == "tr":
                rows.append([])
            if child.tag in ("td", "th"):
                if not rows:
                    rows.append([])          # a cell outside any row
                rows[-1].append(child)
            if child.tag not in ("td", "th"):
                visit(child)

    visit(table)
    grid, spanning = [], {}                  # column -> rows still covered
    for cells in rows:
        row, col, queue = [], 0, list(cells)
        while queue or any(start >= col for start in spanning):
            while col in spanning:
                row.append(None)
                spanning[col] -= 1
                if not spanning[col]:
                    del spanning[col]
                col += 1
            if not queue:
                break
            node = queue.pop(0)
            colspan = _span(node, "colspan")
            row.append(_make_cell(node))
            row.extend([None] * (colspan - 1))
            if _span(node, "rowspan") > 1:
                for covered in range(col, col + colspan):
                    spanning[covered] = _span(node, "rowspan") - 1
            col += colspan
        grid.append(row)
    return grid


def _cell_value(cell) -> str:
    if cell.text:
        return cell.text
    if cell.alts:
        return " ".join(cell.alts)
    return f"#{cell.colour.lstrip('#')}" if cell.colour else ""


# --------------------------------------------------------------------------
# One page
# --------------------------------------------------------------------------

_PAGE_WIDE_KINDS = frozenset(
    {"heading", "shortcut", "menu", "tool", "tab", "caption"})
_PAGE_WIDE_DETAILS = frozenset(
    {"button", "icon", "link", "menu", "tool", "tab", "panel", "utility",
     "dialog", "window", "list", "box", "bar", "toolbar", "page", "wizard"})


class Page:
    """What one help page yielded."""

    def __init__(self, file, html_title=""):
        self.file = file
        self.title = None            # the first level-1 heading, else <title>
        self.html_title = html_title
        self.items = []
        self.shortcuts = []
        self.tables = []
        self.stats = Counter()


class _Extractor:
    """Turns one parsed help page into inventory items."""

    def __init__(self, file, tree):
        self.file = file
        self.page = Page(file, _norm(tree.title))
        self.model = MODEL_PAGE.match(file) is not None
        self.seen = set()
        self.stack = []          # [(level, section text; None for the title)]

    @property
    def section(self):
        for _level, text in reversed(self.stack):
            if text:
                return text
        return None

    def _emit(self, kind, label, detail="", section=None, per_section=False):
        """Append one item unless the page already has it; returns whether it did."""
        label, detail = _norm(label), _norm(detail)
        if not label or kind not in KINDS:
            return False
        # Tabs, buttons, menus, tools, headings and captions are listed once
        # per page however often the page repeats them.  Settings and other
        # names stay per section: the same option can be documented under two.
        wide = (kind in _PAGE_WIDE_KINDS and not per_section) \
            or detail in _PAGE_WIDE_DETAILS
        key = (kind, label, detail, None if wide else section)
        if key in self.seen:
            return False
        self.seen.add(key)
        item = {"kind": kind, "label": label, "detail": detail}
        if section:
            item["section"] = section
        self.page.items.append(item)
        return True

    # -- headings ----------------------------------------------------------
    def _heading(self, level, text):
        text = _norm(text)
        if not text or len(text) > LABEL_MAX:
            return
        if self.page.title is None and level == 1 and not self.stack:
            self.page.title = text
            self.stack = [(1, None)]
            return
        section = self.section
        while self.stack and self.stack[-1][0] >= level:
            self.stack.pop()
        self.stack.append((level, text))
        self.page.stats["headings"] += 1
        self._emit("heading", text, "", section)

    # -- running text ------------------------------------------------------
    def _prose(self, plain, terms, section, group):
        """Harvest the names out of one line of text; returns the tab or
        panel the line names, which then groups the line's other names."""
        if not plain.strip():
            return group
        for sentence, tag in scope_statements(plain):
            self._emit("label", sentence, tag, section)
        skip = 0
        lead = _split_lead(plain, terms)
        if lead:
            label, rest = lead
            kind = ("shortcut" if _is_key(label) else
                    "setting" if section and _SETTINGS_SECTION.search(section)
                    else "label")
            self._emit(kind, label, _short(rest), section)
            skip = 1
        if self.model:
            return group
        text = _norm(plain)
        for match in _MENU_PATH.finditer(text):
            self._emit("menu", f"{match.group(1)} > {_norm(match.group(2))}",
                       "", section)
        for match in _MENU_NAME.finditer(text):
            self._emit("menu", match.group(1), "menu", section)
        for match in _BUTTON_NAME.finditer(text):
            self._emit("label", match.group(1), "button", section)
        return self._names(plain, terms, section, group, skip)

    def _place(self, kind, name, detail, section, group):
        """Emit one emphasised name.  The first tab or panel a line names
        groups the line's other names under it."""
        if kind == "tab" and group is None:
            group = name
        self._emit(kind, name, detail,
                   section if kind == "tab" else (group or section))
        return group

    def _names(self, plain, terms, section, group, skip):
        """The emphasised names of one line, typed by the word after them."""
        index, pending = skip, []

        def flush_pending(inherited=None):
            """Emit the names a ", and/or" joined to the name after them:
            in "Animation, Sound, and Show Link Lights settings" all three
            are settings."""
            nonlocal group
            for name, qualifier, weight in pending:
                kind, detail = _classify(name, qualifier, section)
                if inherited and not detail and kind != "shortcut":
                    kind, detail = inherited
                if weight < 2 and not detail:
                    continue          # italics only count with a qualifier
                group = self._place(kind, name, detail, section, group)
            pending.clear()

        while index < len(terms):
            start, end, weight = terms[index]
            label = plain[start:end].strip()
            following = terms[index + 1][0] if index + 1 < len(terms) else len(plain)
            after = plain[end:following]
            index += 1
            cleaned = _clean_label(label)
            if not cleaned:
                flush_pending()
                continue
            # "File > Save as Pkz" with emphasised parts is one menu path.
            chain = [cleaned]
            while (index < len(terms) and weight == 2 and terms[index][2] == 2
                   and _PATH_GAP.match(after)
                   and not _is_key(chain[-1])
                   and not _is_key(plain[terms[index][0]:terms[index][1]])):
                start, end = terms[index][0], terms[index][1]
                chain.append(_clean_label(plain[start:end]))
                after = plain[end:terms[index + 1][0]] if index + 1 < len(terms) else plain[end:]
                index += 1
            # ... and so is "Options/On the Mac X" right before its item.
            if (len(chain) == 1 and weight == 2 and _SLASH_PATH.match(cleaned)
                    and index < len(terms) and terms[index][2] == 2
                    and not after.strip()
                    and not _is_key(plain[terms[index][0]:terms[index][1]])):
                start, end = terms[index][0], terms[index][1]
                chain.append(_clean_label(plain[start:end]))
                after = plain[end:terms[index + 1][0]] if index + 1 < len(terms) else plain[end:]
                index += 1
            if len(chain) > 1 and all(chain):
                flush_pending()
                self._emit("menu", " > ".join(chain), "", section)
                continue
            qualifier = _next_word(after)
            trailing = _TRAILING_QUALIFIER.match(cleaned) if not qualifier else None
            if trailing:            # the qualifier ends the run: "Interface tab"
                qualifier = trailing.group(2).lower()
            in_menu = _IN_MENU.match(after) if weight >= 1 else None
            if in_menu:            # "Show Viewport item from the View menu"
                flush_pending()
                self._emit("menu", f"{in_menu.group(1).strip()} > {cleaned}", "",
                           section)
                continue
            if (weight >= 1 and _COLON.match(after) and not _is_key(cleaned)
                    and not _QUALIFIERS.get(qualifier)):
                # "CBAC Half-Open Session Multiplier: If the number of ..."
                prefix = plain[max(0, start - 30):start]
                cut = max(prefix.rfind(mark) for mark in (". ", ": ", "; ", "! ", "? "))
                if cut >= 0:
                    prefix = prefix[cut + 2:]
                if len(_norm(prefix)) <= 30 and not _SENTENCE_END.search(prefix):
                    flush_pending()
                    kind = ("setting" if section and _SETTINGS_SECTION.search(section)
                            else "label")
                    self._emit(kind, _lead_label(prefix, cleaned),
                               _short(_first_sentence(after.lstrip()[1:])), section)
                    continue
            if _LIST_GAP.match(after) and index < len(terms):
                pending.append((cleaned, qualifier, weight))
                continue
            kind, detail = _classify(cleaned, qualifier, section)
            if kind == "shortcut":
                flush_pending()     # a key is its own thing, not "the same as" its neighbours
                group = self._place(kind, cleaned, detail, section, group)
                continue
            pending.append((cleaned, qualifier, weight))
            flush_pending((kind, detail))
        flush_pending()
        return group

    def _text_block(self, runs, item=False, name_list=False):
        lines = _lines(runs)
        if not lines:
            return
        text = _norm(" ".join(plain for plain, _terms_ in lines))
        self.page.stats["words"] += len(text.split())
        self.page.stats["items" if item else "paragraphs"] += 1
        section = self.section
        first_plain, first_terms = lines[0]
        # A paragraph that is nothing but bold text is an unnumbered heading.
        if (not item and len(lines) == 1 and len(first_terms) == 1
                and first_terms[0][2] == 2
                and not first_plain[:first_terms[0][0]].strip()
                and first_plain[first_terms[0][1]:].strip() in ("", ":")
                and len(text.rstrip(":")) <= 80):
            level = (self.stack[-1][0] if self.stack else 1) + 1
            self._heading(level, text.rstrip(":").strip())
            return
        if name_list and item:
            self._emit("label", _clip(text, LABEL_MAX), "", section)
            return
        before = len(self.page.items)
        group = None
        for plain, terms in lines:
            group = self._prose(plain, terms, section, group)
        if item and not self.model and len(self.page.items) == before:
            self._emit("label", _clip(text, LABEL_MAX), "", section)

    # -- tables ------------------------------------------------------------
    def _table(self, table):
        page = self.page
        page.stats["tables"] += 1
        grid = table_grid(table)
        rows = [row for row in grid if any(cell is not None for cell in row)]
        width = max((len(row) for row in grid), default=0)
        cells = [cell for row in rows for cell in row if cell is not None]
        summary = _norm(table.attrs.get("summary") or "")
        section = self.section
        tip = "tabletip" in table.classes()
        if (tip or not rows or width <= 1
                or (len(rows) == 1 and any(cell.blocks for cell in cells))):
            # A tip box or a layout table: its content is ordinary content.
            if summary and not tip:
                self._emit("caption", summary, "", section)
            self.run(_blocks(table, 1, []))
            return
        if cells and not any(cell.text for cell in cells) and any(cell.alts for cell in cells):
            # A grid of pictures: each picture's name is one item.
            if summary:
                self._emit("caption", summary, "", section)
            for cell in cells:
                for alt in cell.alts:
                    self._emit("label", alt, "", section)
            return
        header = []
        for row in rows:
            present = [cell for cell in row if cell is not None]
            bold = [cell for cell in present if cell.header]
            if bold and all(cell.header or not _cell_value(cell) for cell in present):
                header.append(row)
            else:
                break
        columns = []
        for col in range(width):
            names = []
            for row in header:
                cell = row[col] if col < len(row) else None
                if cell is not None and cell.text and cell.text not in names:
                    names.append(cell.text)
            columns.append(" / ".join(names))
        data = []
        for row in rows[len(header):]:
            texts = [_cell_value(cell) if cell is not None else "" for cell in row]
            if any(texts):
                data.append((texts, row))
        page.stats["rows"] += len(data)
        if any("shortcut" in name.lower() for name in columns):
            self._shortcuts(columns, data, section)
        else:
            self._rows(columns, data, section)
        if self.file.lower() in VERBATIM_TABLES and data:
            page.tables.append({
                "page": self.file,
                "title": summary or section or "",
                "columns": [name for name in columns] if header else [],
                "rows": [texts for texts, _row in data],
            })

    def _shortcuts(self, columns, data, section):
        action_col = next((col for col, name in enumerate(columns)
                           if "action" in name.lower()), len(columns) - 1)
        for texts, _row in data:
            action = texts[action_col] if action_col < len(texts) else ""
            for col, keys in enumerate(texts):
                if col == action_col or not keys or not _looks_like_keys(keys):
                    continue
                keys = "+".join(part.strip() for part in keys.split("+") if part.strip())
                platform = columns[col].split(" / ")[-1] if columns[col] else ""
                if platform.lower() in ("shortcut", "key", "keys"):
                    platform = ""
                self._emit("shortcut", keys, action, section, per_section=True)
                entry = {"keys": keys, "action": action, "page": self.file}
                if platform:
                    entry["platform"] = platform
                self.page.shortcuts.append(entry)

    def _rows(self, columns, data, section):
        for texts, row in data:
            first = next((i for i, text in enumerate(texts) if text), 0)
            parts = []
            for col in range(first + 1, len(texts)):
                value = texts[col]
                if not value or len(value) > CELL_MAX:
                    continue
                name = columns[col] if col < len(columns) else ""
                parts.append(f"{name}: {value}" if name and len(texts) >= 3 else value)
            self._emit("table-row", _clip(texts[first], LABEL_MAX),
                       " | ".join(parts), section, per_section=True)
        if not self.model:
            # A long cell is an explanation, but it may still name things.
            for _texts, row in data:
                for cell in row:
                    if cell is not None and len(cell.text) > CELL_MAX:
                        group = None
                        for plain, terms in cell.lines:
                            group = self._prose(plain, terms, section, group)

    # -- driver ------------------------------------------------------------
    def run(self, blocks):
        for block in blocks:
            tag = block[0]
            if tag == "h":
                self._heading(block[1], block[2])
            elif tag == "p":
                self._text_block(block[1])
            elif tag == "li":
                self._text_block(block[2], item=True, name_list=block[3])
            elif tag == "img":
                self.page.stats["figures"] += 1
                self._emit("caption", block[1], "", self.section)
            elif tag == "table":
                self._table(block[1])


_KEYS_CELL = re.compile(r"[+]|^(?:esc|escape|enter|return|tab|space|delete|del|"
                        r"insert|home|end|pgup|pgdn|[a-z0-9]|f\d{1,2}|up|down|"
                        r"left|right.*|.*arrow.*|backspace|break|pause)$", re.I)


def _looks_like_keys(text: str) -> bool:
    """A cell of the shortcut table that is a key column rather than a note."""
    return bool(_KEYS_CELL.search(_norm(text)))


def extract_page(file: str, text: str) -> Page:
    """Parse one help page into its named items."""
    tree = parse_tree(text)
    extractor = _Extractor(file, tree)
    extractor.run(_blocks(tree.root, 1, []))
    page = extractor.page
    page.title = page.title or page.html_title
    return page


# --------------------------------------------------------------------------
# Reading and classifying the help folder
# --------------------------------------------------------------------------

_CHARSET = re.compile(rb"""charset\s*=\s*["']?\s*([A-Za-z0-9_.:-]+)""", re.I)
_REFRESH = re.compile(
    r"<meta[^>]+http-equiv\s*=\s*[\"']?refresh[\"']?[^>]*content\s*=\s*[\"']?"
    r"[^\"'>]*url\s*=\s*([^\"'>\s;]+)", re.I)
_FRAMESET = re.compile(r"<frameset\b", re.I)
_TARGET_CONTENT = re.compile(r"<a\b[^>]*\btarget\s*=\s*[\"']?content[\"']?", re.I)
_SEARCH_SCRIPT = re.compile(
    r"<script\b[^>]*\bsrc\s*=\s*[\"']?(?:[./]*)?search[\w.-]*\.js", re.I)


def read_help_text(path: Path) -> str:
    """A page decoded by the charset it declares (some say windows-1252)."""
    raw = path.read_bytes()
    encodings = []
    if raw.startswith(codecs.BOM_UTF8):
        encodings.append("utf-8-sig")
    declared = _CHARSET.search(raw[:4096])
    if declared:
        encodings.append(declared.group(1).decode("ascii", "replace"))
    encodings += ["utf-8", "windows-1252"]
    for encoding in encodings:
        try:
            return raw.decode(encoding)
        except (LookupError, UnicodeDecodeError):
            continue
    return raw.decode("utf-8", errors="replace")


def skip_reason(file: str, text: str) -> str:
    """Why an HTML entry is not a content page (``None`` when it is one)."""
    refresh = _REFRESH.search(text)
    if refresh:
        return f"redirect stub: meta refresh to {refresh.group(1)}"
    if _FRAMESET.search(text) and not re.search(r"<body\b", text, re.I):
        return "frameset shell: holds the help's menu and content frames, no content of its own"
    if len(_TARGET_CONTENT.findall(text)) >= 5:
        return ("help viewer navigation frame (the help's own table of "
                "contents), not an app feature page")
    if _SEARCH_SCRIPT.search(text):
        return "search page: client-side search form and script (Zoom Search Engine)"
    return None


def _folder_reason(entry: Path) -> str:
    known = {
        "commandreference": "CLI command reference pages; inventoried by "
                            "tool/pt_reference_commands.py",
        "ipcapi": "generated Doxygen reference of the Extensions API classes",
        "netconrestapi": "generated reference of the Network Controller REST API",
        "images": "help images",
        "flowcharts": "flowchart images",
        "scripts": "help viewer scripts",
        "files": "PDF documents",
        "ipc": "Java framework archive and API documentation archive",
        "tutorials_files": "support files of the tutorials page",
    }
    count = sum(len(files) for _root, _dirs, files in os.walk(entry))
    return f"{known.get(entry.name.lower(), 'folder, not help pages')} ({count} files)"


def _file_reason(entry: Path) -> str:
    name, ext = entry.name.lower(), entry.suffix.lower()
    if CLI_REFERENCE.match(entry.name):
        return "CLI command reference page; inventoried by tool/pt_reference_commands.py"
    if ext == ".css":
        return "stylesheet"
    if ext == ".js":
        return ("Zoom search engine script" if name in ("search.js", "zoom_index.js", "zoom_pageinfo.js")
                else "Zoom search engine settings script" if name == "settings.js"
                else "script")
    if ext == ".zcfg":
        return "Zoom search engine configuration"
    if ext == ".csv":
        return "language-code data file for the translation process"
    if ext == ".pdf":
        return "PDF document, not HTML"
    return "not a help page"


def _empty_reason(page: Page) -> str:
    stats = page.stats
    if not stats["words"] and not stats["tables"]:
        return "empty page: nothing outside the title"
    return ("prose only: no heading, table row, list label, emphasised name "
            f"or caption to record ({stats['paragraphs']} paragraph(s), "
            f"{stats['items']} list item(s), {stats['tables']} table(s), "
            f"{stats['words']} words)")


def find_boilerplate(pages: list) -> list:
    """Drop navigation labels from the pages and report them.

    Cross-page: a (kind, label) on at least half of the parsed pages and on at
    least ``BOILERPLATE_MIN_PAGES``.  Within a page: the same label at least
    ``BOILERPLATE_REPEATS`` times, making up at least ``BOILERPLATE_DOMINANCE``
    of that page.  Matching ignores case.
    """
    counts, spelling = Counter(), {}
    for page in pages:
        for kind, label in {(item["kind"], item["label"].lower())
                            for item in page["items"]}:
            counts[(kind, label)] += 1
            spelling.setdefault((kind, label), label)
    shared = set()
    if len(pages) >= BOILERPLATE_MIN_PAGES:
        threshold = max(BOILERPLATE_MIN_PAGES,
                        math.ceil(BOILERPLATE_PAGE_SHARE * len(pages)))
        shared = {key for key, count in counts.items() if count >= threshold}
    found = []
    for page in pages:
        local = Counter((item["kind"], item["label"].lower()) for item in page["items"])
        dominant = {key for key, count in local.items()
                    if count >= BOILERPLATE_REPEATS
                    and count >= BOILERPLATE_DOMINANCE * len(page["items"])}
        drop = shared | dominant
        if drop:
            page["items"] = [item for item in page["items"]
                             if (item["kind"], item["label"].lower()) not in drop]
        for kind, label in sorted(dominant):
            found.append({"scope": "page", "file": page["file"], "kind": kind,
                          "label": spelling[(kind, label)],
                          "repeats": local[(kind, label)]})
    for kind, label in sorted(shared):
        found.append({"scope": "pages", "kind": kind, "label": spelling[(kind, label)],
                      "pages": counts[(kind, label)]})
    return found


def build_inventory(help_root: Path) -> dict:
    """Read every entry under ``help_root`` into the inventory dict."""
    pages, skipped, unparsed = [], [], []
    shortcuts, verbatim = [], {key: [] for key in VERBATIM_TABLES.values()}
    for entry in sorted(help_root.iterdir(), key=lambda p: p.name.lower()):
        name = entry.name + ("/" if entry.is_dir() else "")
        if entry.is_dir():
            skipped.append({"file": name, "reason": _folder_reason(entry)})
            continue
        if entry.suffix.lower() not in (".htm", ".html"):
            skipped.append({"file": name, "reason": _file_reason(entry)})
            continue
        if CLI_REFERENCE.match(entry.name):
            skipped.append({"file": name, "reason": _file_reason(entry)})
            continue
        try:
            text = read_help_text(entry)
        except OSError as exc:
            unparsed.append({"file": name, "area": area_for(name), "title": None,
                             "reason": f"could not read the page: {exc}"})
            continue
        reason = skip_reason(entry.name, text)
        if reason is not None:
            skipped.append({"file": name, "reason": reason})
            continue
        try:
            page = extract_page(entry.name, text)
        except Exception as exc:  # noqa: BLE001 - one broken page must not stop the inventory
            unparsed.append({"file": name, "area": area_for(name), "title": None,
                             "reason": f"could not parse the page: {type(exc).__name__}: {exc}"})
            continue
        if page.items:
            record = {
                "file": name,
                "area": area_for(name),
                "title": page.title,
                "items": page.items,
            }
            pages.append(record)
            shortcuts.extend(page.shortcuts)
            for table in page.tables:
                verbatim[VERBATIM_TABLES[name.lower()]].append(table)
        else:
            unparsed.append({"file": name, "area": area_for(name),
                             "title": page.title, "reason": _empty_reason(page)})
    boilerplate = find_boilerplate(pages)
    for record in list(pages):        # a page left with nothing but boilerplate
        if not record["items"]:
            pages.remove(record)
            unparsed.append({"file": record["file"], "area": record["area"],
                             "title": record["title"],
                             "reason": "only navigation boilerplate on this page"})
    unparsed.sort(key=lambda entry: entry["file"].lower())
    area_titles = dict((area_id, title) for area_id, title, _pattern in _AREAS)
    area_titles[_MISC_AREA[0]] = _MISC_AREA[1]
    order = [area_id for area_id, _title, _pattern in _AREAS] + [_MISC_AREA[0]]
    areas = []
    for area_id in order:
        members = [record for record in pages if record["area"] == area_id]
        if members:
            areas.append({"id": area_id, "title": area_titles[area_id],
                          "pages": len(members),
                          "items": sum(len(record["items"]) for record in members)})
    install = help_root.parent.parent if help_root.parent.name.lower() == "help" else help_root
    version = re.search(r"\d+\.\d+(?:\.\d+)*", install.name)
    return {
        "schema": SCHEMA,
        "source": {
            "product": PRODUCT,
            "version": version.group(0) if version else "unknown",
            "path": "help/default",
            "note": SOURCE_NOTE,
        },
        "pages": pages,
        "shortcuts": shortcuts,
        "tables": {
            "timeConstants": verbatim["timeConstants"],
            "portConstants": verbatim["portConstants"],
            "pduStatusColors": verbatim["pduStatusColors"],
        },
        "areas": areas,
        "totals": {"pages": len(pages),
                   "items": sum(len(record["items"]) for record in pages)},
        "boilerplate": boilerplate,
        "skipped": skipped,
        "unparsed": unparsed,
    }


# --------------------------------------------------------------------------
# Output
# --------------------------------------------------------------------------

def format_json(inventory: dict) -> str:
    """Indented JSON with one item, row or shortcut per line: diff-friendly,
    and about half the size of ``json.dump(indent=...)`` for this shape."""
    return _encode(inventory, 0)


def _encode(value, indent: int) -> str:
    pad = " " * indent
    if isinstance(value, dict):
        if not value:
            return "{}"
        inline = json.dumps(value, ensure_ascii=False)
        if len(inline) <= 120:
            return inline
        rows = [f"{pad}  {json.dumps(str(key), ensure_ascii=False)}: "
                f"{_encode(item, indent + 2)}" for key, item in value.items()]
        return "{\n" + ",\n".join(rows) + "\n" + pad + "}"
    if isinstance(value, list):
        if not value:
            return "[]"
        inline = json.dumps(value, ensure_ascii=False)
        if (not any(isinstance(item, (dict, list)) for item in value)
                and len(inline) <= 80):
            return inline
        rows = [f"{pad}  {_encode(item, indent + 2)}" for item in value]
        return "[\n" + ",\n".join(rows) + "\n" + pad + "]"
    return json.dumps(value, ensure_ascii=False)


def resolve_help_root(path: Path):
    """The ``help/default`` folder: given as such, or as the install folder."""
    try:
        nested = path / "help" / "default"
        if nested.is_dir():
            return nested
        if path.is_dir() and any(child.suffix.lower() in (".htm", ".html")
                                 for child in path.iterdir()):
            return path
    except OSError:
        return None
    return None


def summary(inventory: dict, out: Path) -> str:
    lines = [
        f"pages: {inventory['totals']['pages']} parsed, "
        f"{len(inventory['skipped'])} skipped, {len(inventory['unparsed'])} unparsed; "
        f"items: {inventory['totals']['items']}",
        f"shortcuts: {len(inventory['shortcuts'])}",
    ]
    for key, tables in inventory["tables"].items():
        lines.append(f"tables.{key}: {len(tables)} table(s), "
                     f"{sum(len(table['rows']) for table in tables)} row(s)")
    lines.append(f"boilerplate: {len(inventory['boilerplate'])} label(s)")
    for entry in inventory["unparsed"]:
        lines.append(f"unparsed: {entry['file']}: {entry['reason']}")
    lines.append(f"wrote {out}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):   # file names and reasons need not be console-safe
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(errors="replace")
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--help-root", default=str(DEFAULT_HELP_ROOT),
                        help="Packet Tracer's install folder or its "
                             "help/default folder (default: %(default)s)")
    parser.add_argument("--out", default=str(DEFAULT_OUT),
                        help="JSON file to write (default: %(default)s)")
    args = parser.parse_args(argv)

    help_root = resolve_help_root(Path(args.help_root))
    if help_root is None:
        print(f"help folder not found: {args.help_root} (expected Packet "
              "Tracer's help/default folder, or the install folder that "
              "contains it)", file=sys.stderr)
        return 2
    try:
        inventory = build_inventory(help_root)
    except OSError as exc:
        print(f"could not read the help folder: {exc}", file=sys.stderr)
        return 2
    out = Path(args.out)
    try:
        out.parent.mkdir(parents=True, exist_ok=True)
        with open(out, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(format_json(inventory) + "\n")
    except OSError as exc:
        print(f"could not write {out}: {exc}", file=sys.stderr)
        return 2
    print(summary(inventory, out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
