"""The Packet Tracer capture helper: files and clipboard in, PNG and text out."""
from __future__ import annotations

import importlib.util
import struct
import sys
import zlib
from pathlib import Path

import pytest

_here = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location(
    "pt_reference_capture", _here / "pt_reference_capture.py")
capture = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = capture
_spec.loader.exec_module(capture)


def _decoded(png: bytes) -> tuple[int, int, bytes]:
    """(width, height, filter-stripped RGB rows) of an 8-bit RGB PNG."""
    assert png[:8] == b"\x89PNG\r\n\x1a\n"
    width, height, depth, colour = struct.unpack(">IIBB", png[16:26])
    assert (depth, colour) == (8, 2), "8 bits per channel, RGB, no alpha"
    data = b""
    position = 8
    while position < len(png):
        size = struct.unpack(">I", png[position:position + 4])[0]
        if png[position + 4:position + 8] == b"IDAT":
            data += png[position + 8:position + 8 + size]
        position += 12 + size
    raw = zlib.decompress(data)
    row = width * 3 + 1
    return width, height, b"".join(
        raw[y * row + 1:(y + 1) * row] for y in range(height))


def test_encode_png_writes_rgb_in_the_right_order():
    # One row of two pixels: BGRA blue-opaque, then BGRA red-opaque.
    bgra = bytes([255, 0, 0, 255, 0, 0, 255, 255])
    width, height, rgb = _decoded(capture.encode_png(bgra, 2, 1))
    assert (width, height) == (2, 1)
    assert rgb == bytes([0, 0, 255, 255, 0, 0])


def test_encode_png_keeps_rows_apart():
    bgra = bytes([1, 2, 3, 255]) * 2 + bytes([9, 8, 7, 255]) * 2
    width, height, rgb = _decoded(capture.encode_png(bgra, 2, 2))
    assert (width, height) == (2, 2)
    assert rgb == bytes([3, 2, 1, 3, 2, 1, 7, 8, 9, 7, 8, 9])


@pytest.mark.parametrize("width,height", [(0, 1), (2, 0), (2, 2)])
def test_encode_png_refuses_a_buffer_that_does_not_match(width, height):
    with pytest.raises(ValueError):
        capture.encode_png(bytes(12), width, height)


def test_crop_bgra_cuts_the_rectangle_out():
    # 3x2 pixels; pixel (x, y) is stored as x + 10 * y in every channel.
    bgra = bytes(value for y in range(2) for x in range(3)
                 for value in (x + 10 * y, x + 10 * y, x + 10 * y, 255))
    out = capture.crop_bgra(bgra, 3, 1, 0, 2, 2)
    assert list(out) == [1, 1, 1, 255, 2, 2, 2, 255, 11, 11, 11, 255, 12, 12, 12, 255]


@pytest.mark.parametrize("rectangle", [(-1, 0, 2, 1), (2, 0, 2, 1), (0, 1, 3, 2), (0, 0, 0, 1)])
def test_crop_bgra_refuses_a_rectangle_outside_the_buffer(rectangle):
    with pytest.raises(ValueError):
        capture.crop_bgra(bytes(4 * 3 * 2), 3, *rectangle)


def test_distinct_colours_counts_what_is_there():
    one = bytes([1, 2, 3, 255]) * 500
    many = b"".join(bytes([n, n, n, 255]) for n in range(256))
    assert capture.distinct_colours(one) == 1
    assert capture.distinct_colours(many) == 256


def test_normalize_text_makes_every_line_ending_a_newline():
    assert capture.normalize_text("a\r\nb\rc\nd") == "a\nb\nc\nd"


def test_text_stats_reports_what_a_transcript_needs_to_know():
    text = "show clock\n*\xa0\n\ttab"
    stats = capture.text_stats(text)
    assert stats == {"characters": len(text), "lines": 3, "nonAsciiCharacters": 1,
                     "unusualCodepoints": ["U+00A0"]}


class _StubWindows:
    """Stands in for the Win32 layer, so the rules can be tested anywhere."""

    def __init__(self, text: str = "", windows: list[dict] | None = None):
        self.text = text
        self.windows_list = windows or []
        self.captured: list[tuple[int, str]] = []

    def windows(self, exe: str = capture.PACKET_TRACER_EXE) -> list[dict]:
        return self.windows_list

    def clipboard_text(self, retries: int = 20, delay: float = 0.05) -> str:
        return self.text

    def set_clipboard_text(self, text: str, retries: int = 20, delay: float = 0.05) -> None:
        self.text = text

    def capture(self, hwnd: int, method: str):
        if method not in ("auto", "screen", "printwindow"):
            raise capture.CaptureError(f"unknown capture method {method!r}")
        self.captured.append((hwnd, method))
        return bytes([9, 9, 9, 255]) * 16, 4, 4, "printwindow"


def _window(hwnd: int, title: str, width: int = 100, **overrides) -> dict:
    frame = {"left": 0, "top": 0, "right": width, "bottom": 50}
    window = {"hwnd": hwnd, "title": title, "class": "Qt", "visible": True,
              "minimized": False, "foreground": False, "rect": frame, "frame": frame}
    window.update(overrides)
    return window


def _use(monkeypatch, stub: _StubWindows) -> _StubWindows:
    monkeypatch.setattr(capture, "_win32", lambda: stub)
    return stub


def test_screen_copy_is_refused_unless_the_window_is_in_front(tmp_path, monkeypatch):
    # A screen copy records whatever covers the window, so it needs the window in front.
    stub = _use(monkeypatch, _StubWindows(windows=[_window(1, "R1", foreground=False)]))
    with pytest.raises(capture.CaptureError, match="not in front"):
        capture.command_shot(tmp_path / "r1.png", "R1", None, "screen")
    assert stub.captured == []


def test_the_default_method_renders_a_covered_window(tmp_path, monkeypatch):
    stub = _use(monkeypatch, _StubWindows(windows=[_window(1, "R1", foreground=False)]))
    result = capture.command_shot(tmp_path / "shots" / "r1.png", "R1", None, "auto")
    assert result == {"out": str(tmp_path / "shots" / "r1.png"), "width": 4, "height": 4,
                      "method": "printwindow", "window": {"title": "R1", "class": "Qt",
                                                          "frame": _window(1, "R1")["frame"]}}
    # The layer is asked for `auto` and reports which method it fell back to.
    assert stub.captured == [(1, "auto")]
    assert (tmp_path / "shots" / "r1.png").read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"


def test_an_unknown_capture_method_is_refused():
    with pytest.raises(capture.CaptureError, match="unknown capture method"):
        _StubWindows().capture(1, "telepathy")


def test_pick_window_prefers_the_title_then_the_handle_then_the_largest():
    windows = [_window(1, "Cisco Packet Tracer", 900), _window(2, "R1", 300),
               _window(3, "R1 - Config", 200)]
    assert capture._pick_window(windows, "R1 - Config", None)["hwnd"] == 3
    assert capture._pick_window(windows, "r1", None)["hwnd"] == 2  # the largest whose title has "r1"
    assert capture._pick_window(windows, None, 3)["hwnd"] == 3
    assert capture._pick_window(windows, None, None)["hwnd"] == 1
    with pytest.raises(capture.CaptureError, match="no Packet Tracer window titled"):
        capture._pick_window(windows, "SW9", None)
    with pytest.raises(capture.CaptureError, match="not a visible Packet Tracer window"):
        capture._pick_window(windows, None, 99)


def test_pick_window_ignores_hidden_and_minimised_windows():
    windows = [_window(1, "R1", visible=False), _window(2, "SW1", minimized=True)]
    with pytest.raises(capture.CaptureError, match="no visible window"):
        capture._pick_window(windows, None, None)


def test_clipboard_is_saved_verbatim_apart_from_line_endings(tmp_path, monkeypatch):
    _use(monkeypatch, _StubWindows(text="R1#show clock\r\n*0:14:35\rR1#"))
    stats = capture.command_clipboard(tmp_path / "raw" / "r1.txt")
    assert (tmp_path / "raw" / "r1.txt").read_text(encoding="utf-8") == "R1#show clock\n*0:14:35\nR1#"
    assert stats["characters"] == 26 and stats["lines"] == 3


def test_clipboard_text_that_is_only_spaces_is_still_saved(tmp_path, monkeypatch):
    # Advancing a pager puts spaces on the clipboard; that is real content.
    _use(monkeypatch, _StubWindows(text="   "))
    assert capture.command_clipboard(tmp_path / "pager.txt")["characters"] == 3


def test_an_empty_clipboard_is_an_error(tmp_path, monkeypatch):
    _use(monkeypatch, _StubWindows(text=""))
    with pytest.raises(capture.CaptureError, match="empty"):
        capture.command_clipboard(tmp_path / "empty.txt")


def test_put_reads_a_utf8_file_onto_the_clipboard(tmp_path, monkeypatch):
    stub = _use(monkeypatch, _StubWindows())
    source = tmp_path / "batch.txt"
    source.write_bytes("\nenable\r\n show clock\n".encode("utf-8"))
    stats = capture.command_put(source)
    assert stub.text == "\nenable\n show clock\n"
    assert stats["lines"] == 3


@pytest.mark.parametrize("content", [b"", b"\xff\xfe"])
def test_put_refuses_an_empty_or_undecodable_file(tmp_path, monkeypatch, content):
    _use(monkeypatch, _StubWindows(text="untouched"))
    source = tmp_path / "batch.txt"
    source.write_bytes(content)
    with pytest.raises(capture.CaptureError):
        capture.command_put(source)


def test_info_needs_nothing_but_the_environment(monkeypatch):
    stub = _use(monkeypatch, _StubWindows(windows=[_window(1, "Cisco Packet Tracer", 1920)]))
    stub.screen = lambda: {"width": 1920, "height": 1080, "realPixels": True}
    info = capture.command_info()
    assert info["python"] == sys.version.split()[0]
    assert "packetTracer" in info and "os" in info


@pytest.mark.skipif(sys.platform != "win32", reason="the Win32 layer exists only here")
def test_the_windows_layer_is_built_once_per_process(monkeypatch):
    monkeypatch.setattr(capture, "_WIN32", None)
    first = capture._win32()
    assert isinstance(first, capture._Win32)
    assert capture._win32() is first


@pytest.mark.skipif(sys.platform == "win32", reason="the Win32 layer exists here")
def test_windows_commands_say_so_off_windows(monkeypatch):
    monkeypatch.setattr(capture, "_WIN32", None)
    with pytest.raises(capture.CaptureError, match="Windows session"):
        capture.command_windows()
