"""The request guard, at the HTTP boundary.

``H._guard`` runs before every handler, because the handlers click and type.
The Origin check was the whole of the cross-origin defence, and a page can
send a GET without an Origin header: an image tag, a script tag or a
``no-cors`` fetch all omit it.  A GET is all that ``/srv/probe``, ``/inspect``
and ``/shot`` need, and with the engine started by hand there is no token
either, so such a request reached the handlers.

These tests drive the engine's REAL server (through ``build_server``) with
hand-built requests, so they pin what the socket actually answers:

* a browser request labelled cross-site, or same-site from another port, is
  refused even with no Origin header
* a request carrying no Sec-Fetch-Site at all is served - the app's own
  client sends none, and it must keep working exactly as before
* Origin is still refused on its own
* the Host check is untouched
* a plain client is never asked for a header it does not send

They need neither Packet Tracer nor Tesseract.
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
    """The engine's real server on a free loopback port."""
    port = _free_port()
    srv = pt.build_server(host="127.0.0.1", port=port, handler=_QuietHandler)
    th = threading.Thread(target=srv.serve_forever, daemon=True)
    th.start()
    try:
        yield port
    finally:
        srv.shutdown()
        srv.server_close()


def _get(port: int, path: str, headers: dict | None = None):
    """(status, decoded-body). A raw connection, so no client adds headers."""
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    try:
        conn.request("GET", path, headers=headers or {})
        r = conn.getresponse()
        body = r.read().decode() or "{}"
        try:
            decoded = json.loads(body)
        except Exception:
            decoded = None
        return r.status, decoded
    finally:
        conn.close()


# ---------------------------------------------------------------------------
# the guard itself
# ---------------------------------------------------------------------------

def test_a_cross_site_request_is_refused_without_an_origin_header(engine):
    status, body = _get(engine, "/health", {"Sec-Fetch-Site": "cross-site"})
    assert status == 403
    assert body == {"ok": False,
                    "error": "Cross-site requests are not accepted."}


def test_same_site_from_another_port_is_refused_too(engine):
    # Another page served from 127.0.0.1 on a different port is the "same
    # site" as far as the browser is concerned, and still another origin.
    for value in ("same-site", "Same-Site", " same-site "):
        status, _ = _get(engine, "/health", {"Sec-Fetch-Site": value})
        assert status == 403, f"Sec-Fetch-Site={value!r} was served"


def test_the_side_effecting_gets_are_covered_by_the_same_guard(engine):
    # These are the endpoints a GET alone can trigger. None of them may be
    # reached from a page, so each is refused before its handler runs.
    for path in ("/srv/probe", "/inspect", "/shot"):
        status, body = _get(engine, path, {"Sec-Fetch-Site": "cross-site"})
        assert status == 403, path
        assert body["ok"] is False, path


def test_a_request_with_no_fetch_metadata_is_served(engine):
    # The Flutter app's client sends no Sec-Fetch-* headers. This is the
    # request shape it makes, and it must answer exactly as before the
    # check existed.
    status, body = _get(engine, "/health")
    assert status == 200
    assert body["ok"] is True


def test_a_typed_url_is_served(engine):
    # A person opening the health URL in a browser tab sends "none".
    status, _ = _get(engine, "/health", {"Sec-Fetch-Site": "none"})
    assert status == 200


def test_origin_is_still_refused_on_its_own(engine):
    status, body = _get(engine, "/health", {"Origin": "https://example.com"})
    assert status == 403
    assert body["error"] == "Cross-origin requests are not accepted."


def test_a_non_loopback_host_is_still_refused(engine):
    # DNS-rebinding defence: a page on a name that resolves to 127.0.0.1
    # sends that name as Host. The Sec-Fetch check must not have replaced it.
    status, body = _get(
        engine, "/health",
        {"Host": "attacker.example", "Sec-Fetch-Site": "same-origin"},
    )
    assert status == 403
    assert "loopback" in body["error"]


def test_a_same_origin_label_with_a_loopback_host_is_served(engine):
    status, _ = _get(engine, "/health", {"Sec-Fetch-Site": "same-origin"})
    assert status == 200


def test_the_check_holds_with_a_token_set_too(engine, monkeypatch):
    # With the app starting the engine there IS a token. The refusal must not
    # depend on which mode the engine is in: a cross-site request is refused
    # even when it somehow carries the right token.
    monkeypatch.setenv("NETBUILDER_SIDECAR_TOKEN", "test-engine-token")
    auth = {"Authorization": "Bearer test-engine-token"}
    status, body = _get(engine, "/health", {**auth, "Sec-Fetch-Site": "cross-site"})
    assert status == 403
    assert body["error"] == "Cross-site requests are not accepted."

    # And the app's own request shape - token, no fetch metadata - is served.
    status, body = _get(engine, "/health", auth)
    assert status == 200
    assert body["ok"] is True

    status, _ = _get(engine, "/health", {**auth, "Sec-Fetch-Site": "same-origin"})
    assert status == 200


def test_a_missing_token_is_still_its_own_refusal(engine, monkeypatch):
    # The new check must not have loosened the token check underneath it.
    # /health is tokenless by design, so /status is the endpoint probed.
    monkeypatch.setenv("NETBUILDER_SIDECAR_TOKEN", "test-engine-token")
    status, body = _get(engine, "/status")
    assert status == 401
    assert "token" in body["error"].lower()
    status, _ = _get(
        engine, "/status", {"Authorization": "Bearer test-engine-token"},
    )
    assert status == 200
