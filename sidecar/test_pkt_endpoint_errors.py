"""Errors on the offline .pkt endpoints must come back as the right HTTP code.

Four handlers in ``do_POST`` catch ``(ValueError, pkt_codec.PktFormatError)``.
``pkt_codec`` was never imported in ``pt_autopilot``, and an ``except``
clause is evaluated only when an exception reaches it. So a corrupt or
non-Packet-Tracer save - the exact case the clause exists for - raised
NameError while Python was building the tuple:

* ``/pkt/deep_audit`` and ``/pkt/audit`` fell through to their last-resort
  handler: a 500 reading ``name 'pkt_codec' is not defined``.
* ``/pkt/diff`` and ``/pkt/grade`` have no last-resort handler, so the
  NameError left ``do_POST`` and the client got no response at all.

Both turn a readable "this is not a .pkt" into a mystery. These tests post
a corrupt file to each endpoint and pin the 400 with the real reason.

Also pinned here: the calibration load. It was module-level code that
called ``save_cal()`` before ``save_cal`` was defined, so the stale-value
migration raised NameError on every start and never persisted.
"""
from __future__ import annotations

import http.client
import json
import socket
import threading

import pytest

import pt_autopilot as pt


def _free_port() -> int:
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


class _QuietHandler(pt.H):
    def log_message(self, *a):  # keep the suite quiet
        pass


@pytest.fixture
def engine():
    port = _free_port()
    srv = pt.build_server(host="127.0.0.1", port=port, handler=_QuietHandler)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        yield port
    finally:
        srv.shutdown()
        srv.server_close()


def _post(port: int, path: str, payload: dict):
    """(status, decoded-body-or-raw-text). None status = no HTTP response."""
    body = json.dumps(payload).encode()
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
    try:
        conn.request(
            "POST", path, body=body,
            headers={"Content-Type": "application/json",
                     "Content-Length": str(len(body))},
        )
        r = conn.getresponse()
        raw = r.read().decode() or "{}"
        try:
            return r.status, json.loads(raw)
        except Exception:
            return r.status, raw
    except (http.client.RemoteDisconnected, ConnectionError, socket.timeout):
        return None, None
    finally:
        conn.close()


@pytest.fixture
def corrupt_pkt(tmp_path):
    """Bytes that are neither an encrypted save nor plain XML."""
    path = tmp_path / "not_a_save.pkt"
    path.write_bytes(b"this is not a packet tracer file at all, sorry")
    return str(path)


def test_the_codec_module_is_imported_where_the_handlers_use_it():
    # The except clauses name ``pkt_codec`` directly. This is the line the
    # whole file depends on: without the name, every test below regresses.
    assert hasattr(pt, "pkt_codec"), (
        "pt_autopilot catches pkt_codec.PktFormatError but never imports "
        "pkt_codec"
    )


@pytest.mark.parametrize("path", ["/pkt/deep_audit", "/pkt/audit"])
def test_a_corrupt_save_is_a_400_with_the_reason(engine, corrupt_pkt, path):
    status, body = _post(engine, path, {"path": corrupt_pkt})
    assert status == 400, f"{path}: {status} {body}"
    assert body["ok"] is False
    assert "pkt_codec" not in str(body.get("error"))
    assert body.get("error"), "the 400 must say why the file was refused"


def test_a_corrupt_save_on_diff_is_a_400_not_a_dropped_connection(
        engine, corrupt_pkt, tmp_path):
    # /pkt/diff has no last-resort handler: before the import was added the
    # NameError escaped do_POST and the connection closed with no reply.
    other = tmp_path / "also_not_a_save.pkt"
    other.write_bytes(b"still not a save")
    status, body = _post(
        engine, "/pkt/diff", {"pathA": corrupt_pkt, "pathB": str(other)},
    )
    assert status == 400, f"/pkt/diff answered {status}"
    assert body["ok"] is False


def test_a_corrupt_save_on_grade_is_a_400_not_a_dropped_connection(
        engine, corrupt_pkt):
    status, body = _post(
        engine, "/pkt/grade", {"path": corrupt_pkt, "plan": {"nodes": []}},
    )
    assert status == 400, f"/pkt/grade answered {status}"
    assert body["ok"] is False


def test_a_missing_save_is_still_a_404(engine, tmp_path):
    status, body = _post(
        engine, "/pkt/deep_audit", {"path": str(tmp_path / "absent.pkt")},
    )
    assert status == 404
    assert body["ok"] is False


# ---------------------------------------------------------------------------
# the calibration load
# ---------------------------------------------------------------------------

def test_a_stale_calibration_value_is_repaired_and_reported(tmp_path, monkeypatch):
    stale = tmp_path / "cal.json"
    stale.write_text(json.dumps({"model_row": 0.5, "model_col_step": 0.01}))
    monkeypatch.setattr(pt, "CAL_FILE", str(stale))
    saved_row = pt.CAL["model_row"]
    saved_step = pt.CAL["model_col_step"]
    try:
        repaired = pt._load_cal()
        assert repaired is True
        assert pt.CAL["model_row"] == pt.CAL_DEFAULTS["model_row"]
        assert pt.CAL["model_col_step"] == pt.CAL_DEFAULTS["model_col_step"]
    finally:
        pt.CAL["model_row"] = saved_row
        pt.CAL["model_col_step"] = saved_step


def test_a_current_calibration_file_reports_nothing_to_write(
        tmp_path, monkeypatch):
    current = tmp_path / "cal.json"
    current.write_text(json.dumps({"model_row": pt.CAL_DEFAULTS["model_row"]}))
    monkeypatch.setattr(pt, "CAL_FILE", str(current))
    assert pt._load_cal() is False


def test_a_missing_calibration_file_is_not_an_error(tmp_path, monkeypatch):
    monkeypatch.setattr(pt, "CAL_FILE", str(tmp_path / "nothing-here.json"))
    assert pt._load_cal() is False


def test_a_broken_calibration_file_does_not_stop_the_load(tmp_path, monkeypatch):
    broken = tmp_path / "cal.json"
    broken.write_text("{not json at all")
    monkeypatch.setattr(pt, "CAL_FILE", str(broken))
    assert pt._load_cal() is False


def test_the_repair_is_persisted_once_save_cal_exists(tmp_path, monkeypatch):
    # The load used to call save_cal from inside itself. Now the caller
    # writes, and the stale value is gone from the file after one start.
    stale = tmp_path / "cal.json"
    stale.write_text(json.dumps({"model_row": 0.5}))
    monkeypatch.setattr(pt, "CAL_FILE", str(stale))
    saved_row = pt.CAL["model_row"]
    try:
        assert pt._load_cal() is True
        pt.save_cal()
        on_disk = json.loads(stale.read_text())
        assert on_disk["model_row"] == pt.CAL_DEFAULTS["model_row"]
        # A second start finds nothing left to repair.
        assert pt._load_cal() is False
    finally:
        pt.CAL["model_row"] = saved_row
