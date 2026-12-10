"""Packet Tracer file plumbing, extracted into pkt_files.py.

Paths are resolved defensively because they arrive over HTTP, hashes and
infos describe the bytes on disk, backups never overwrite, and the
companion manifest round-trips beside the .pkt it describes. The engine
keeps thin `_pkt_*` wrappers; these tests pin both layers.
"""
from __future__ import annotations

import hashlib
import os

import pytest

import pkt_files
import pt_autopilot as pt


@pytest.fixture
def lab(tmp_path):
    path = tmp_path / "office lab.pkt"
    path.write_bytes(b"abc")
    return path


def test_resolve_accepts_a_real_pkt_path(lab):
    assert pkt_files.resolve_pkt_path(str(lab)) == os.path.abspath(str(lab))
    assert pt._pkt_path(str(lab)) == os.path.abspath(str(lab))


def test_resolve_rejects_parent_segments_before_normalizing(lab):
    with pytest.raises(ValueError):
        pkt_files.resolve_pkt_path(r"C:\labs\..\secret.pkt", must_exist=False)
    with pytest.raises(ValueError):
        pt._pkt_path("../escape.pkt", must_exist=False)


def test_resolve_rejects_other_extensions_and_missing_files(tmp_path):
    with pytest.raises(ValueError):
        pkt_files.resolve_pkt_path(str(tmp_path / "notes.txt"),
                                   must_exist=False)
    with pytest.raises(FileNotFoundError):
        pkt_files.resolve_pkt_path(str(tmp_path / "no-such-lab.pkt"))


def test_sha256_and_info_describe_the_same_bytes(lab):
    expected = hashlib.sha256(b"abc").hexdigest()
    assert pkt_files.pkt_sha256(str(lab)) == expected
    assert pt._pkt_sha256(str(lab)) == expected

    info = pkt_files.pkt_info(str(lab))
    assert info["name"] == "office lab.pkt"
    assert info["bytes"] == 3
    assert info["sha256"] == expected
    assert info["format"] == "pkt"
    assert info["binaryAuthority"] == "Packet Tracer"
    assert pt._pkt_info(str(lab)) == info


def test_backup_copies_without_overwriting(lab, tmp_path):
    backup_dir = tmp_path / "backups"
    first = pkt_files.pkt_backup(str(lab), str(backup_dir))
    second = pkt_files.pkt_backup(str(lab), str(backup_dir))

    assert first != second
    for made in (first, second):
        assert os.path.isfile(made)
        with open(made, "rb") as stream:
            assert stream.read() == b"abc"
    assert os.path.basename(first).startswith("office_lab-")


def test_backup_wrapper_uses_the_configured_dir(lab, tmp_path, monkeypatch):
    monkeypatch.setattr(pt, "PKT_BACKUP_DIR", str(tmp_path / "engine-backups"))
    made = pt._pkt_backup(str(lab))
    assert os.path.dirname(made) == str(tmp_path / "engine-backups")
    assert os.path.isfile(made)


def test_manifest_round_trips_beside_the_file(lab):
    assert pkt_files.pkt_manifest_path(str(lab)) == str(lab) + ".netbuilder.json"
    assert pkt_files.pkt_manifest(str(lab)) is None

    companion = pkt_files.pkt_write_manifest(str(lab), {"project": "office"})
    assert companion == pkt_files.pkt_manifest_path(str(lab))
    assert os.path.isfile(companion)

    read = pkt_files.pkt_manifest(str(lab))
    assert read["project"] == "office"
    assert read["schema"] == 1
    assert read["pkt"]["sha256"] == hashlib.sha256(b"abc").hexdigest()
    assert pt._pkt_manifest(str(lab)) == read


def test_a_corrupt_manifest_reads_as_none_and_reports(lab):
    companion = pkt_files.pkt_manifest_path(str(lab))
    with open(companion, "w", encoding="utf-8") as stream:
        stream.write("{not json")

    errors = []
    assert pkt_files.pkt_manifest(str(lab), on_error=errors.append) is None
    assert errors and "unreadable" in errors[0]
    # The engine wrapper stays silent (it logs through the run journal).
    assert pt._pkt_manifest(str(lab)) is None


def test_out_dir_precedence_explicit_env_default(tmp_path, monkeypatch):
    explicit = tmp_path / "explicit"
    env_dir = tmp_path / "from-env"
    default = tmp_path / "default"
    monkeypatch.setenv("NETBUILDER_PKT_DIR", str(env_dir))

    assert pkt_files.pkt_out_dir(str(explicit), str(default)) == str(explicit)
    assert pkt_files.pkt_out_dir("", str(default)) == str(env_dir)
    monkeypatch.delenv("NETBUILDER_PKT_DIR")
    assert pkt_files.pkt_out_dir("", str(default)) == str(default)
    assert explicit.is_dir() and env_dir.is_dir() and default.is_dir()


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(pytest.main([__file__, "-q"]))
