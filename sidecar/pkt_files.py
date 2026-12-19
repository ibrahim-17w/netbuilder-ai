"""Packet Tracer file plumbing: paths, hashes, backups, manifests.

Extracted from pt_autopilot.py unchanged in behaviour (the engine keeps
thin wrappers under the old `_pkt_*` names, so call sites and tests are
untouched). Everything here works on files the caller names; the backup
and output directories are passed in explicitly because the engine (and
its tests) can relocate them.
"""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import time
from pathlib import Path

try:
    import path_guard
    from shots_evidence import safe_stem
except ImportError:  # pragma: no cover - package import fallback
    from . import path_guard
    from .shots_evidence import safe_stem


def resolve_pkt_path(raw: str, must_exist: bool = True) -> str:
    """Resolve a user-selected .pkt path without changing the file.

    The path arrives over HTTP when the engine serves another device, so a
    plain `..` segment is rejected even after normalization: a legitimate
    client always names a real file outright, and one that games the
    resolver is probing, not auditing.
    """
    raw_value = str(raw or "").strip()
    # The raw check comes first: abspath collapses `..` before the parts
    # ever see it, so only the caller's own segments prove the probe.
    if ".." in Path(raw_value.replace("\\", "/")).parts:
        raise ValueError("The path must not contain '..' segments.")
    value = os.path.abspath(os.path.expanduser(raw_value))
    if not value.lower().endswith(".pkt"):
        raise ValueError("Only Packet Tracer .pkt files are supported here.")
    if must_exist and not os.path.isfile(value):
        raise FileNotFoundError(f"Packet Tracer file not found: {value}")
    return value


def pkt_sha256(path: str) -> str:
    # The caller names the file (possibly over HTTP), so it is read through
    # the traversal-refusing opener, not bare open().
    digest = hashlib.sha256()
    with path_guard.open_state(path, "rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def pkt_info(path: str) -> dict:
    stat = os.stat(path)
    return {
        "path": path,
        "name": os.path.basename(path),
        "bytes": stat.st_size,
        "modified": time.strftime("%Y-%m-%d %H:%M:%S",
                                   time.localtime(stat.st_mtime)),
        "sha256": pkt_sha256(path),
        "format": "pkt",
        "binaryAuthority": "Packet Tracer",
    }


def pkt_manifest_path(path: str) -> str:
    return path + ".netbuilder.json"


def pkt_backup(path: str, backup_dir: str) -> str:
    os.makedirs(backup_dir, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    stem = safe_stem(os.path.splitext(os.path.basename(path))[0])
    target = os.path.join(backup_dir, f"{stem}-{stamp}.pkt")
    # Avoid a same-second collision without overwriting an older backup.
    suffix = 1
    candidate = target
    while os.path.exists(candidate):
        candidate = os.path.join(backup_dir,
                                 f"{stem}-{stamp}-{suffix}.pkt")
        suffix += 1
    shutil.copy2(path, candidate)
    return candidate


def pkt_manifest(path: str, on_error=None) -> dict | None:
    companion = pkt_manifest_path(path)
    if not os.path.isfile(companion):
        return None
    try:
        with path_guard.open_state(companion, encoding="utf-8") as stream:
            value = json.load(stream)
        return value if isinstance(value, dict) else None
    except Exception as exc:
        if on_error is not None:
            on_error(f"PKT companion manifest unreadable: {exc}")
        return None


def pkt_write_manifest(path: str, manifest: dict) -> str:
    # Validate once, then derive both names from the validated companion, so
    # the temp file and the file it replaces are the same checked path.
    companion = path_guard.ensure_no_traversal(pkt_manifest_path(path))
    payload = dict(manifest or {})
    payload["schema"] = 1
    payload["pkt"] = pkt_info(path)
    payload["generated"] = time.strftime("%Y-%m-%d %H:%M:%S")
    temp = companion + ".tmp"
    with path_guard.open_state(temp, "w", encoding="utf-8") as stream:
        json.dump(payload, stream, indent=2)
    os.replace(temp, companion)
    return companion


def pkt_out_dir(override: str = "", default_dir: str = "") -> str:
    """Resolve the artifact directory: explicit > NETBUILDER_PKT_DIR > default."""
    path = (override or os.environ.get("NETBUILDER_PKT_DIR") or default_dir)
    path = os.path.abspath(path)
    os.makedirs(path, exist_ok=True)
    return path
