"""The engine's model gateway: the one place the provider key is handled.

``model_gateway`` builds the in-process gateway from the settings the app
pushes once per run (POST /llm_config) and sends the repair prompts through
it. It had no tests at all. That matters more here than anywhere else in the
engine, because the module is where a credential is:

* the key must reach the provider config and nothing else - not the cache
  key, not a URL, not an error message
* the base URL is user-set, so it is validated before it is dialled
* a gateway built from one key must never be reused for another
* privacy mode (``reset``) must drop a gateway that was built with a key

The gateway object itself is replaced with a recording fake, so no test
touches the network. One test builds the REAL gateway from the same config,
to pin that the library still accepts the shape this module produces.
"""
from __future__ import annotations

import json
import threading

import pytest

import model_gateway as mg


# ---------------------------------------------------------------------------
# the fake gateway
# ---------------------------------------------------------------------------

class _Response:
    def __init__(self, status_code=200, payload=None, raw=None):
        self.status_code = status_code
        self._payload = payload
        self._raw = raw

    def json(self):
        if self._raw is not None:
            raise ValueError("not json")
        return self._payload


class _FakeGateway:
    """Records what the engine asked for; answers however the test set up."""

    instances: list = []
    fail_init: Exception | None = None
    answer: _Response | None = None
    request_error: Exception | None = None
    close_error: Exception | None = None
    init_delay: float = 0.0

    def __init__(self, config=None):
        if _FakeGateway.init_delay:
            threading.Event().wait(_FakeGateway.init_delay)
        if _FakeGateway.fail_init is not None:
            raise _FakeGateway.fail_init
        self.config = config
        self.requests = []
        self.closed = False
        _FakeGateway.instances.append(self)

    def request(self, method, path, json=None, timeout=None):
        self.requests.append(
            {"method": method, "path": path, "json": json, "timeout": timeout})
        if _FakeGateway.request_error is not None:
            raise _FakeGateway.request_error
        return _FakeGateway.answer

    def close(self):
        self.closed = True
        if _FakeGateway.close_error is not None:
            raise _FakeGateway.close_error


class _FakeRg:
    Gateway = _FakeGateway


@pytest.fixture
def fake_gateway(monkeypatch):
    """The module talks to a fresh recording fake; nothing is cached."""
    monkeypatch.setattr(mg, "rg", _FakeRg)
    monkeypatch.setattr(mg, "HAS_GATEWAY", True)
    monkeypatch.setattr(mg, "IMPORT_ERROR", "")
    _FakeGateway.instances = []
    _FakeGateway.fail_init = None
    _FakeGateway.answer = None
    _FakeGateway.request_error = None
    _FakeGateway.close_error = None
    _FakeGateway.init_delay = 0.0
    mg.reset()
    yield _FakeGateway
    _FakeGateway.answer = None
    mg.reset()


KEY = "sk-provider-secret-0123456789"
SETTINGS = dict(provider="gemini", model="repair-model", base_url="", api_key=KEY)


# ---------------------------------------------------------------------------
# the config
# ---------------------------------------------------------------------------

def test_gemini_needs_a_model_and_a_key():
    with pytest.raises(mg.GatewayUnavailable, match="no model selected"):
        mg.config_for("gemini", "", "", KEY)
    with pytest.raises(mg.GatewayUnavailable, match="no provider key"):
        mg.config_for("gemini", "repair-model", "", "   ")


def test_gemini_config_carries_the_key_and_one_route():
    config = mg.config_for("gemini", " repair-model ", "", f"  {KEY}  ")
    provider = config["providers"][mg.PROVIDER]
    assert provider == {"vendor": "gemini", "key": KEY}
    assert list(config["providers"]) == [mg.PROVIDER]
    assert config["routes"] == {
        "repair-model": {"to": f"{mg.PROVIDER}/repair-model"}}
    # In-process only: no UI and no admin API beside the engine.
    assert config["ui"] is False
    assert config["log"] == "off"


def test_an_unknown_provider_name_means_the_built_in_one():
    config = mg.config_for("whatever", "m", "", KEY)
    assert config["providers"][mg.PROVIDER]["vendor"] == "gemini"


def test_openai_compatible_keeps_the_users_base_url():
    config = mg.config_for(
        "openai", "m", "http://127.0.0.1:8080/v1/", "local-key")
    provider = config["providers"][mg.PROVIDER]
    assert provider["formats"] == ["openai-chat"]
    assert provider["base_url"] == "http://127.0.0.1:8080/v1"
    assert provider["key"] == "local-key"


def test_a_local_endpoint_may_be_used_without_a_key():
    provider = mg.config_for(
        "openai", "m", "http://127.0.0.1:8080/v1", "")["providers"][mg.PROVIDER]
    assert "key" not in provider


@pytest.mark.parametrize("base_url", [
    "", "   ", "127.0.0.1:8080/v1", "localhost/v1",
    "file:///etc/passwd", "ftp://host/v1", "gopher://host", "http://",
    "javascript:alert(1)", "//host/v1",
])
def test_an_address_that_is_not_an_http_origin_is_refused(base_url):
    # The base URL is typed by the user. Anything that is not an http(s)
    # origin is refused here, before anything dials it.
    with pytest.raises(mg.GatewayUnavailable,
                       match="Invalid model provider address"):
        mg.config_for("openai", "m", base_url, "k")


@pytest.mark.parametrize("base_url", ["https://api.example.com/v1",
                                      "HTTP://Example.COM/v1"])
def test_http_and_https_origins_are_accepted(base_url):
    provider = mg.config_for("openai", "m", base_url, "k")["providers"][
        mg.PROVIDER]
    assert provider["base_url"] == base_url.rstrip("/")


# ---------------------------------------------------------------------------
# the key never leaks
# ---------------------------------------------------------------------------

def test_the_cache_key_hashes_the_key_instead_of_carrying_it():
    print_one = mg.fingerprint("gemini", "m", "", KEY)
    assert KEY not in repr(print_one)
    assert print_one[3] != KEY and len(print_one[3]) == 16
    # Same key, same fingerprint; another key, another fingerprint.
    assert print_one == mg.fingerprint("gemini", "m", "", KEY)
    assert print_one != mg.fingerprint("gemini", "m", "", KEY + "x")


def test_the_key_appears_in_exactly_one_place_in_the_config():
    # Once, as the provider's key - never in a route, a URL or a log field.
    for provider, base_url in (("gemini", ""),
                               ("openai", "http://127.0.0.1:8080/v1")):
        text = json.dumps(
            mg.config_for(provider, "repair-model", base_url, KEY))
        assert text.count(KEY) == 1, provider


def test_the_cache_never_holds_the_key_in_a_readable_form(fake_gateway):
    mg._gateway("gemini", "m", "", KEY)
    # The docstring's promise: the cache key says which settings a gateway
    # was built from "without keeping the credential readable beside it".
    assert KEY not in repr(mg._CACHED)
    assert mg._CACHED["fingerprint"][3] != KEY


def test_a_request_failure_is_wrapped_and_truncated(fake_gateway):
    long_error = TimeoutError("timed out dialing " + "x" * 400)
    _FakeGateway.request_error = long_error
    with pytest.raises(mg.GatewayUnavailable) as info:
        mg.complete("fix this", **SETTINGS)
    assert str(info.value).startswith("gateway request failed: ")
    assert len(str(info.value)) <= len("gateway request failed: ") + 120


# ---------------------------------------------------------------------------
# the cache
# ---------------------------------------------------------------------------

def test_one_gateway_is_built_per_settings_revision(fake_gateway):
    first = mg._gateway("gemini", "m", "", KEY)
    again = mg._gateway("gemini", "m", "", KEY)
    assert first is again
    assert len(_FakeGateway.instances) == 1
    assert first.config["providers"][mg.PROVIDER]["key"] == KEY


@pytest.mark.parametrize("changed", [
    {"api_key": KEY + "-new"},
    {"model": "other-model"},
    {"provider": "openai", "base_url": "http://127.0.0.1:8080/v1"},
])
def test_new_settings_never_reuse_the_gateway_built_for_the_old_ones(
        fake_gateway, changed):
    old = mg._gateway("gemini", "m", "", KEY)
    settings = {"provider": "gemini", "model": "m", "base_url": "",
                "api_key": KEY, **changed}
    new = mg._gateway(settings["provider"], settings["model"],
                      settings["base_url"], settings["api_key"])
    assert new is not old
    assert old.closed is True, "the gateway holding the old key must be closed"
    assert len(_FakeGateway.instances) == 2


def test_without_the_wheel_the_caller_is_told_and_nothing_is_cached(
        fake_gateway, monkeypatch):
    monkeypatch.setattr(mg, "HAS_GATEWAY", False)
    monkeypatch.setattr(mg, "IMPORT_ERROR", "No module named 'respan_gateway'")
    with pytest.raises(mg.GatewayUnavailable,
                       match="respan-gateway is not installed"):
        mg._gateway("gemini", "m", "", KEY)
    assert _FakeGateway.instances == []
    assert mg._CACHED["gateway"] is None
    assert mg.available() is False


def test_a_gateway_the_library_refuses_becomes_gateway_unavailable(
        fake_gateway):
    _FakeGateway.fail_init = ValueError("bad config shape")
    with pytest.raises(mg.GatewayUnavailable, match="gateway config refused"):
        mg._gateway("gemini", "m", "", KEY)
    assert mg._CACHED["gateway"] is None


def test_bad_settings_keep_their_own_reason_and_cache_nothing(fake_gateway):
    # The settings are validated while the gateway is being constructed.
    # That refusal is about the settings, so it must come back as written -
    # not wrapped as "gateway config refused".
    with pytest.raises(mg.GatewayUnavailable,
                       match="Invalid model provider address"):
        mg._gateway("openai", "m", "file:///etc/passwd", "k")
    with pytest.raises(mg.GatewayUnavailable, match="no provider key"):
        mg._gateway("gemini", "m", "", "")
    assert _FakeGateway.instances == []
    assert mg._CACHED["gateway"] is None


def test_concurrent_callers_build_exactly_one_gateway(fake_gateway):
    _FakeGateway.init_delay = 0.05
    results = []
    barrier = threading.Barrier(8)

    def build():
        barrier.wait()
        results.append(mg._gateway("gemini", "m", "", KEY))

    threads = [threading.Thread(target=build) for _ in range(8)]
    for t in threads:
        t.start()
    for t in threads:
        t.join(5)
    assert len(_FakeGateway.instances) == 1
    assert all(r is results[0] for r in results)


# ---------------------------------------------------------------------------
# reset (privacy mode)
# ---------------------------------------------------------------------------

def test_reset_closes_the_gateway_that_held_the_key(fake_gateway):
    gateway = mg._gateway("gemini", "m", "", KEY)
    mg.reset()
    assert gateway.closed is True
    assert mg._CACHED["gateway"] is None
    assert mg._CACHED["fingerprint"] is None
    # The next call builds afresh; nothing built with the old key survives.
    rebuilt = mg._gateway("gemini", "m", "", KEY)
    assert rebuilt is not gateway


def test_reset_with_nothing_cached_is_harmless(fake_gateway):
    mg.reset()
    mg.reset()
    assert _FakeGateway.instances == []


def test_a_close_that_raises_does_not_break_reset(fake_gateway):
    _FakeGateway.close_error = RuntimeError("already closed")
    mg._gateway("gemini", "m", "", KEY)
    mg.reset()
    assert mg._CACHED["gateway"] is None


# ---------------------------------------------------------------------------
# complete
# ---------------------------------------------------------------------------

def _ok(payload, status_code=200):
    _FakeGateway.answer = _Response(status_code=status_code, payload=payload)


def test_complete_sends_one_chat_shaped_request_and_returns_the_text(
        fake_gateway):
    _ok({"choices": [{"message": {"role": "assistant",
                                  "content": "  no shutdown\n"}}]})
    reply = mg.complete("the prompt", **SETTINGS)
    assert reply == "no shutdown"
    sent = _FakeGateway.instances[0].requests
    assert len(sent) == 1
    assert sent[0]["method"] == "POST"
    assert sent[0]["path"] == "/v1/chat/completions"
    assert sent[0]["json"] == {
        "model": "repair-model",
        "messages": [{"role": "user", "content": "the prompt"}],
        "stream": False,
    }
    assert sent[0]["timeout"] == 20.0


def test_a_custom_timeout_is_passed_through(fake_gateway):
    _ok({"choices": [{"message": {"content": "ok"}}]})
    mg.complete("p", **SETTINGS, timeout=3.5)
    assert _FakeGateway.instances[0].requests[0]["timeout"] == 3.5


@pytest.mark.parametrize("payload, expected", [
    ({"choices": []}, ""),
    ({"choices": [{"message": {}}]}, ""),
    ({"choices": [{"message": {"content": "   "}}]}, ""),
    ({}, ""),
    ({"choices": [{"message": {"content": 42}}]}, "42"),
])
def test_an_answer_with_no_usable_text_is_an_empty_string(
        fake_gateway, payload, expected):
    _ok(payload)
    assert mg.complete("p", **SETTINGS) == expected


def test_a_body_that_is_not_json_is_an_empty_string(fake_gateway):
    _FakeGateway.answer = _Response(raw="<html>502 Bad Gateway</html>")
    assert mg.complete("p", **SETTINGS) == ""


@pytest.mark.parametrize("status", [400, 401, 429, 500, 503])
def test_an_http_error_is_reported_as_the_status(fake_gateway, status):
    _ok({"error": "nope"}, status_code=status)
    with pytest.raises(RuntimeError, match=f"model provider HTTP {status}"):
        mg.complete("p", **SETTINGS)


def test_a_transport_failure_is_gateway_unavailable_so_the_caller_can_fall_back(
        fake_gateway):
    _FakeGateway.request_error = ConnectionResetError("reset by peer")
    with pytest.raises(mg.GatewayUnavailable):
        mg.complete("p", **SETTINGS)


def test_complete_without_the_wheel_raises_before_any_request(
        fake_gateway, monkeypatch):
    monkeypatch.setattr(mg, "HAS_GATEWAY", False)
    with pytest.raises(mg.GatewayUnavailable):
        mg.complete("p", **SETTINGS)
    assert _FakeGateway.instances == []


def test_without_the_wheel_the_module_still_imports_and_says_so():
    # The gateway is optional: an older install or a stripped bundle has no
    # wheel, and the engine must still load and keep its direct request. The
    # module is imported a second time, in isolation, with the wheel blocked,
    # so the running engine's own state is untouched.
    import importlib.util
    import sys

    blocked = sys.modules.get("respan_gateway")
    sys.modules["respan_gateway"] = None  # makes the import raise
    try:
        spec = importlib.util.spec_from_file_location(
            "_model_gateway_without_wheel", mg.__file__)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    finally:
        if blocked is None:
            sys.modules.pop("respan_gateway", None)
        else:
            sys.modules["respan_gateway"] = blocked
    assert module.HAS_GATEWAY is False
    assert module.available() is False
    assert "respan_gateway" in module.IMPORT_ERROR
    with pytest.raises(module.GatewayUnavailable, match="not installed"):
        module.complete("p", **SETTINGS)


# ---------------------------------------------------------------------------
# the real library still accepts this config
# ---------------------------------------------------------------------------

@pytest.mark.skipif(not mg.available(), reason="respan-gateway not installed")
@pytest.mark.parametrize("provider, base_url", [
    ("gemini", ""),
    ("openai", "http://127.0.0.1:8080/v1"),
    ("openai", "https://api.example.com/v1"),
])
def test_the_real_gateway_builds_from_this_config(provider, base_url):
    # No request is made: construction only. The config turns the UI off, so
    # the library's own listing calls answer 404 - the probe is that a
    # gateway exists and can carry a request. If the library changes what a
    # config must look like, this is the test that says so.
    gateway = mg.rg.Gateway(
        config=mg.config_for(provider, "repair-model", base_url, KEY))
    try:
        assert callable(gateway.request)
        assert callable(gateway.close)
    finally:
        gateway.close()
