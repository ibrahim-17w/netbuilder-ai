"""Evidence screenshots, read-only for the chat.

Extracted from pt_autopilot.py unchanged in behaviour: the chat can attach a
frame the run already captured, so "what is it looking at?" is answered from
the actual pixels. Everything here only reads; nothing writes to the shots
folder or touches the live screen.

The shots directory is passed in explicitly because the engine (and its
tests) can relocate it; containment is always enforced against the
configured folder.
"""
from __future__ import annotations

import base64
import os
import re
import time

SHOT_MAX_BYTES = 8 * 1024 * 1024
SHOT_LIST_LIMIT = 60


def safe_stem(s: str) -> str:
    """Sanitize a name for use inside file paths (device names etc.)."""
    return re.sub(r"[^A-Za-z0-9_\-]", "_", (s or ""))[:60] or "unnamed"


def shot_name(name: str) -> str:
    """Sanitize a requested screenshot name the same way `shot()` wrote it.

    `shot()` keeps the extension but sanitizes both halves, so a request has
    to be normalized identically before the containment check - otherwise a
    legitimate file would 404 while a crafted name could still be probed.
    """
    stem, dot, ext = str(name or "").rpartition(".")
    if dot and ext:
        safe = safe_stem(stem) + "." + safe_stem(ext)
    else:
        safe = safe_stem(str(name)) + ".png"
    return safe if safe.lower().endswith(".png") else ""


def shot_listing(shots_dir: str, limit: int = SHOT_LIST_LIMIT) -> list:
    """Recent evidence screenshots, newest first.  Never raises."""
    rows = []
    try:
        # `_`-prefixed names are scratch files (`_ocr_tmp.png` from the OCR
        # pass), not evidence - they must not show up in the picker.
        names = [n for n in os.listdir(shots_dir)
                 if n.lower().endswith(".png")
                 and not n.startswith("_")
                 and os.path.isfile(os.path.join(shots_dir, n))]
    except Exception:
        return []
    for name in names:
        path = os.path.join(shots_dir, name)
        try:
            stat = os.stat(path)
        except Exception:
            continue
        rows.append({
            "name": name,
            "bytes": stat.st_size,
            "epoch": stat.st_mtime,
            "modified": time.strftime("%Y-%m-%d %H:%M:%S",
                                       time.localtime(stat.st_mtime)),
        })
    rows.sort(key=lambda row: row["epoch"], reverse=True)
    return rows[:max(1, min(200, int(limit or SHOT_LIST_LIMIT)))]


def read_shot(shots_dir: str, name: str,
              limit_bytes: int = SHOT_MAX_BYTES) -> dict:
    """One evidence screenshot as base64, or {} when it is not readable."""
    safe = shot_name(name)
    if not safe:
        return {}
    # Resolve against the *configured* evidence folder (a packaged build or
    # a test may relocate it) and enforce containment against that folder, so
    # a read can never walk out of the place screenshots actually live.
    try:
        base = os.path.realpath(shots_dir)
        path = os.path.realpath(os.path.join(shots_dir, safe))
    except Exception:
        return {}
    if not (path == base or path.startswith(base + os.sep)):
        return {}
    if os.path.basename(path) != safe:
        return {}
    try:
        if not os.path.isfile(path):
            return {}
        size = os.path.getsize(path)
        if size <= 0 or size > limit_bytes:
            return {}
        with open(path, "rb") as stream:
            data = stream.read()
    except Exception:
        return {}
    return {
        "name": safe,
        "bytes": len(data),
        "mimeType": "image/png",
        "modified": time.strftime("%Y-%m-%d %H:%M:%S",
                                  time.localtime(os.path.getmtime(path))),
        "data": base64.b64encode(data).decode("ascii"),
    }
