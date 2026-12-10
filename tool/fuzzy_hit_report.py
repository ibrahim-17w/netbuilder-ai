#!/usr/bin/env python3
"""Rank the fuzzy spelling corrections recorded in a diagnostics log.

Every pipeline turn in which the guarded fuzzy pass fired leaves one
``fuzzy-token`` record in the always-local diagnostics log
(``[2026-...Z] fuzzy-token: firewoll->firewall, gatewaay->gateway``).
A single sighting is noise; a correction users keep needing is a missing
row in the hand-curated typo table. This tool mines one or more exports -
diagnostics ``.log``/``.txt`` files, pasted log text saved to a file, or a
``.zip`` archive carrying ``netbuilder.log`` - and prints the pairs ranked
by sightings, grouped by what to do with them:

* ``add to _typos`` - one ``from`` token maps to a single ``to`` for more
  than 80% of its sightings, so the pair is a safe table entry;
* ``ambiguous - review`` - anything else at or above the threshold: the
  same typed token is corrected different ways, so a human should look
  before a table entry freezes one guess in.

Pairs below ``--min-count`` sightings (default 2) are counted in the
summary but not listed. With ``--dart-out`` the tool also writes a
commented Dart snippet of the suggested ``'from': 'to',`` entries, ready
to paste into the ``_typos`` map in ``lib/services/casual_english.dart``.
It never edits app files itself: the snippet only ever goes to the path
named by ``--dart-out``, and that path is refused if it points at the
app's own typo table.

One ``fuzzy-token`` line is one turn (one pipeline run). ``count`` is the
occurrences of a pair; ``turns`` is the distinct lines it appeared in, so
a pair repeated twice inside one turn counts twice but turns once.
Consistency is computed over ALL sightings of the typed token, not just
the pairs above threshold.

Usage:
    python tool/fuzzy_hit_report.py path/to/netbuilder.log
    python tool/fuzzy_hit_report.py diagnostics.zip pasted.log
    python tool/fuzzy_hit_report.py diagnostics.zip --min-count 3 \
        --dart-out suggested_typos.dart

Exit codes: 0 on success (including "no hits"), 2 when an input is
missing/unreadable, a zip carries no log, or the snippet cannot be
written. Malformed ``fuzzy-token`` lines are skipped and counted, never
fatal. Nothing here touches the app; the logs are read-only input.
"""
from __future__ import annotations

import argparse
import re
import sys
import zipfile
from collections import Counter
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
CASUAL_ENGLISH = REPO_ROOT / "lib" / "services" / "casual_english.dart"
DEFAULT_MIN_COUNT = 2
CONSISTENCY_THRESHOLD = 0.80

# `[2026-01-01T00:00:00.000Z] fuzzy-token: firewoll->firewall, ...`
# The bracketed stamp is optional so log text pasted without timestamps
# (the kind in the task description, minus the stamp) still parses.
_FUZZY_LINE = re.compile(r"^(?:\[[^\]]*\]\s*)?fuzzy-token\s*:\s*(.*)$")


class ParsedHits:
    """Everything mined from a set of logs, malformed lines included.

    A plain class (like the rest of this tool) rather than a dataclass so
    the module loads cleanly when a test pulls it in via importlib
    without registering it in sys.modules first.
    """

    def __init__(self, pair_counts=None, pair_turns=None, turns=0,
                 skipped_lines=0, skipped_pairs=0):
        self.pair_counts = Counter() if pair_counts is None \
            else Counter(pair_counts)
        self.pair_turns = Counter() if pair_turns is None \
            else Counter(pair_turns)
        self.turns = turns                    # lines with >= 1 valid pair
        self.skipped_lines = skipped_lines    # fuzzy lines with no pair
        self.skipped_pairs = skipped_pairs    # malformed `from->to` chunks

    @property
    def total_hits(self) -> int:
        return sum(self.pair_counts.values())

    @property
    def unique_pairs(self) -> int:
        return len(self.pair_counts)

    def __eq__(self, other):
        if not isinstance(other, ParsedHits):
            return NotImplemented
        return (self.pair_counts == other.pair_counts
                and self.pair_turns == other.pair_turns
                and self.turns == other.turns
                and self.skipped_lines == other.skipped_lines
                and self.skipped_pairs == other.skipped_pairs)

    def __repr__(self):
        return (f"ParsedHits(pair_counts={self.pair_counts!r}, "
                f"pair_turns={self.pair_turns!r}, turns={self.turns!r}, "
                f"skipped_lines={self.skipped_lines!r}, "
                f"skipped_pairs={self.skipped_pairs!r})")


class PairHit:
    """One (typed, corrected) pair that cleared the sighting threshold."""

    __slots__ = ("typed", "corrected", "count", "turns", "typed_total")

    def __init__(self, typed, corrected, count, turns, typed_total):
        self.typed = typed
        self.corrected = corrected
        self.count = count              # occurrences, in-turn dups included
        self.turns = turns              # distinct lines the pair was in
        self.typed_total = typed_total  # all sightings of `typed`, any `to`

    @property
    def consistency(self) -> float:
        """Share of this typed token's sightings corrected to this pair."""
        if not self.typed_total:
            return 0.0
        return self.count / self.typed_total

    def __eq__(self, other):
        if not isinstance(other, PairHit):
            return NotImplemented
        return (self.typed, self.corrected, self.count, self.turns,
                self.typed_total) == (other.typed, other.corrected,
                                      other.count, other.turns,
                                      other.typed_total)

    def __hash__(self):
        return hash((self.typed, self.corrected, self.count, self.turns,
                     self.typed_total))

    def __repr__(self):
        return (f"PairHit(typed={self.typed!r}, "
                f"corrected={self.corrected!r}, count={self.count!r}, "
                f"turns={self.turns!r}, typed_total={self.typed_total!r})")


def parse_line(line: str) -> tuple[list[tuple[str, str]], int] | None:
    """Parse one log line.

    Returns ``None`` for lines that are not ``fuzzy-token`` records,
    otherwise ``(valid pairs, malformed chunks)`` - either half may be
    empty. Pairs are lower-cased because the pipeline emits lower-cased
    corrections and the ``_typos`` table is keyed lower-case.
    """
    match = _FUZZY_LINE.match(line.strip())
    if match is None:
        return None
    payload = match.group(1).strip()
    if not payload:
        return [], 1
    pairs: list[tuple[str, str]] = []
    skipped = 0
    for chunk in payload.split(","):
        parts = chunk.split("->")
        if len(parts) != 2:
            skipped += 1
            continue
        typed = " ".join(parts[0].split()).lower()
        corrected = " ".join(parts[1].split()).lower()
        if not typed or not corrected or typed == corrected:
            skipped += 1
            continue
        pairs.append((typed, corrected))
    return pairs, skipped


def parse_lines(lines) -> ParsedHits:
    """Aggregate pair counts and distinct-turn counts over log lines."""
    parsed = ParsedHits()
    for line in lines:
        result = parse_line(line)
        if result is None:
            continue
        pairs, skipped = result
        parsed.skipped_pairs += skipped
        if not pairs:
            parsed.skipped_lines += 1
            continue
        parsed.turns += 1
        seen: set[tuple[str, str]] = set()
        for pair in pairs:
            parsed.pair_counts[pair] += 1
            if pair not in seen:
                parsed.pair_turns[pair] += 1
                seen.add(pair)
    return parsed


def parse_text(text: str) -> ParsedHits:
    """Aggregate pair counts over one decoded log."""
    return parse_lines(text.splitlines())


def classify_pairs(pair_counts, pair_turns=None, *,
                   min_count: int = DEFAULT_MIN_COUNT
                   ) -> tuple[list[PairHit], list[PairHit]]:
    """Split above-threshold pairs into (suggested, ambiguous), ranked.

    A pair is suggested only when it is the dominant correction for its
    typed token AND that dominance exceeds 80% of ALL sightings of the
    token. Both lists sort by count descending, then typed, then
    corrected, so equal counts rank deterministically.
    """
    if min_count < 1:
        raise ValueError("--min-count must be at least 1")
    typed_totals: Counter = Counter()
    for (typed, _corrected), count in pair_counts.items():
        typed_totals[typed] += count
    dominant: dict[str, str] = {}
    for typed in typed_totals:
        candidates = [(corrected, count)
                      for (t, corrected), count in pair_counts.items()
                      if t == typed]
        # Most sightings wins; ties break on the correction's name so the
        # choice is stable (a tie can never clear 80% anyway).
        dominant[typed] = sorted(candidates, key=lambda c: (-c[1], c[0]))[0][0]

    hits: list[PairHit] = []
    for (typed, corrected), count in pair_counts.items():
        if count < min_count:
            continue
        turns = pair_turns.get((typed, corrected), count) \
            if pair_turns is not None else count
        hits.append(PairHit(typed, corrected, count, turns,
                            typed_totals[typed]))
    hits.sort(key=lambda h: (-h.count, h.typed, h.corrected))

    suggested: list[PairHit] = []
    ambiguous: list[PairHit] = []
    for hit in hits:
        if (hit.corrected == dominant[hit.typed]
                and hit.consistency > CONSISTENCY_THRESHOLD):
            suggested.append(hit)
        else:
            ambiguous.append(hit)
    return suggested, ambiguous


def _format_hit(hit: PairHit) -> str:
    return (f"  x{hit.count} {hit.typed!r} -> {hit.corrected!r} "
            f"({hit.turns} turn(s), {hit.consistency * 100:.1f}% "
            f"of {hit.typed!r})")


def summary(parsed: ParsedHits, suggested: list[PairHit],
            ambiguous: list[PairHit], *,
            min_count: int = DEFAULT_MIN_COUNT) -> str:
    below = parsed.unique_pairs - len(suggested) - len(ambiguous)
    lines = [
        f"fuzzy-token hits: {parsed.total_hits} occurrence(s) in "
        f"{parsed.turns} turn(s), {parsed.unique_pairs} unique pair(s)",
        f"skipped: {parsed.skipped_lines} malformed line(s) "
        f"({parsed.skipped_pairs} malformed pair(s))",
        f"threshold: pairs with >= {min_count} sighting(s); suggested "
        f"only when one correction exceeds 80% of its typed token",
        f"below threshold: {below} pair(s) (< {min_count} sighting(s))",
        "add to _typos:",
    ]
    lines.extend(_format_hit(hit) for hit in suggested)
    if not suggested:
        lines.append("  (none above threshold)")
    lines.append("ambiguous - review:")
    lines.extend(_format_hit(hit) for hit in ambiguous)
    if not ambiguous:
        lines.append("  (none above threshold)")
    return "\n".join(lines)


def _dart_string(token: str) -> str:
    """A single-quoted Dart literal body: escapes keep tokens paste-safe."""
    return (token.replace("\\", "\\\\")
                 .replace("'", "\\'")
                 .replace("$", "\\$"))


def dart_snippet(suggested: list[PairHit], *,
                 min_count: int = DEFAULT_MIN_COUNT,
                 sources=()) -> str:
    """Commented ``'from': 'to',`` lines to paste inside ``_typos``.

    Only the consistent (suggested) pairs are emitted, ranked by count;
    ambiguous pairs stay in the printed report for a human to judge.
    """
    ranked = sorted(suggested, key=lambda h: (-h.count, h.typed, h.corrected))
    origin = ", ".join(sources) if sources else "diagnostics log(s)"
    entries = "entry" if len(ranked) == 1 else "entries"
    lines = [
        "// Suggested additions to _typos in "
        "lib/services/casual_english.dart.",
        f"// Generated by tool/fuzzy_hit_report.py from {origin}: "
        f"{len(ranked)} {entries} with >= {min_count} sighting(s) and "
        f">80% consistency.",
        "// Paste the lines below inside the _typos map literal and "
        "review each one first.",
    ]
    if ranked:
        for hit in ranked:
            lines.append(
                f"    '{_dart_string(hit.typed)}': "
                f"'{_dart_string(hit.corrected)}', "
                f"// x{hit.count} in {hit.turns} turn(s)")
    else:
        lines.append("// (no consistent pairs met the threshold; "
                     "nothing to paste.)")
    return "\n".join(lines) + "\n"


def _decode(archive: zipfile.ZipFile, member: str) -> str:
    return archive.read(member).decode("utf-8", errors="replace")


def _read_zip(path: Path) -> list[tuple[str, str]]:
    """Text of a zip's log member(s): netbuilder.log, else fuzzy-token."""
    sources: list[tuple[str, str]] = []
    with zipfile.ZipFile(path) as archive:
        members = [name for name in archive.namelist()
                   if not name.endswith(("/", "\\"))]

        def normalised(name: str) -> str:
            return name.replace("\\", "/").lower()

        primary = [name for name in members
                   if normalised(name).endswith("netbuilder.log")]
        if primary:
            chosen, cache = primary, {}
        else:
            named = [name for name in members
                     if "fuzzy-token" in normalised(name)]
            if named:
                chosen, cache = named, {}
            else:
                # Last resort quoted by the spec: a text member whose
                # contents carry fuzzy-token records (e.g. pasted log
                # text re-exported under some other name).
                chosen, cache = [], {}
                for name in members:
                    if Path(name).suffix.lower() not in (".log", ".txt"):
                        continue
                    cache[name] = _decode(archive, name)
                    if "fuzzy-token" in cache[name]:
                        chosen.append(name)
                if not chosen:
                    raise ValueError(
                        "no netbuilder.log or fuzzy-token member "
                        f"found in zip: {path}")
        for name in chosen:
            text = cache[name] if name in cache else _decode(archive, name)
            sources.append((f"{path.name}!{name}", text))
    return sources


def read_sources(inputs) -> list[tuple[str, str]]:
    """Decode every input (log/text file or zip) to (label, text) pairs."""
    sources: list[tuple[str, str]] = []
    for raw in inputs:
        path = Path(raw)
        if not path.is_file():
            raise FileNotFoundError(str(path))
        if path.suffix.lower() == ".zip":
            sources.extend(_read_zip(path))
        else:
            sources.append((path.name, path.read_text(
                encoding="utf-8", errors="replace")))
    return sources


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("inputs", nargs="+",
                        help="diagnostics .log/.txt file(s) or .zip "
                             "archive(s) to mine")
    parser.add_argument("--min-count", type=int, default=DEFAULT_MIN_COUNT,
                        help="list pairs seen at least this many times "
                             "(default: %(default)s)")
    parser.add_argument("--dart-out",
                        help="write a commented Dart snippet of the "
                             "suggested _typos entries to this path")
    args = parser.parse_args(argv)

    if args.min_count < 1:
        print("--min-count must be at least 1", file=sys.stderr)
        return 2
    try:
        sources = read_sources(args.inputs)
    except FileNotFoundError as exc:
        print(f"input not found: {exc}", file=sys.stderr)
        return 2
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as exc:
        print(f"could not read input: {exc}", file=sys.stderr)
        return 2

    parsed = parse_lines(line for _label, text in sources
                         for line in text.splitlines())
    suggested, ambiguous = classify_pairs(
        parsed.pair_counts, parsed.pair_turns, min_count=args.min_count)

    out = None
    if args.dart_out:
        out = Path(args.dart_out)
        if out.resolve() == CASUAL_ENGLISH.resolve():
            print(f"refusing to overwrite app file: {out} "
                  "(paste the snippet by hand instead)", file=sys.stderr)
            return 2
        snippet = dart_snippet(suggested, min_count=args.min_count,
                               sources=[label for label, _ in sources])
        try:
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_text(snippet, encoding="utf-8")
        except OSError as exc:
            print(f"could not write dart snippet: {exc}", file=sys.stderr)
            return 2

    print(summary(parsed, suggested, ambiguous, min_count=args.min_count))
    if out is not None:
        entries = "entry" if len(suggested) == 1 else "entries"
        print(f"wrote {len(suggested)} suggested {entries} -> {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
