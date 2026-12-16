#!/usr/bin/env python3
"""Read-only capture helpers for the Packet Tracer reference fixtures.

Step 1 of the Packet Tracer parity work records what a real Packet Tracer
shows, so the workspace can be checked against it instead of against
opinion (see test/fixtures/pt_reference/manifest.json). This tool is the
sink for those captures: it writes what is already on screen, or already
on the clipboard, into a file.

It never sends a keystroke or a mouse event and never reads another
application's interface. It writes the path given with --out, and with
`put` it replaces the clipboard text; that is the whole point of `put`,
because Packet Tracer's own Paste button carries the clipboard into a
device CLI without any typing. Getting Packet Tracer into the state
worth capturing is done separately, by the operator.

    python tool/pt_reference_capture.py info
    python tool/pt_reference_capture.py windows
    python tool/pt_reference_capture.py shot --out ui/shots/main.png
    python tool/pt_reference_capture.py clipboard --out cli/raw/router.txt
    python tool/pt_reference_capture.py put --in cli/raw/batch.txt

info works anywhere. windows, shot, clipboard and put need a Windows
session; the pure helpers they share work anywhere, so the tests run on
CI.
"""
from __future__ import annotations

import argparse
import ctypes
import json
import os
import struct
import sys
import time
import zlib
from ctypes import wintypes
from pathlib import Path

PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
SRCCOPY = 0x00CC0020
DWMWA_EXTENDED_FRAME_BOUNDS = 9
PW_RENDERFULLCONTENT = 0x00000002
CF_UNICODETEXT = 13
GMEM_MOVEABLE = 0x0002
PACKET_TRACER_EXE = "packettracer.exe"
# A capture with this few colours is a blank surface, not a window.
BLANK_COLOURS = 2


class CaptureError(RuntimeError):
    """A capture could not be made. The message says what blocked it."""


# --- Pure helpers (work on any platform) ---------------------------------


def encode_png(bgra: bytes, width: int, height: int) -> bytes:
    """Encode a top-down BGRA buffer as an 8-bit RGB PNG (alpha dropped)."""
    pixels = width * height
    if width <= 0 or height <= 0:
        raise ValueError("width and height must be positive")
    if len(bgra) != pixels * 4:
        raise ValueError(
            f"expected {pixels * 4} bytes for {width}x{height}, got {len(bgra)}")
    rgb = bytearray(pixels * 3)
    # Pixels are contiguous across rows, so each plane is one strided view.
    rgb[0::3] = bgra[2::4]
    rgb[1::3] = bgra[1::4]
    rgb[2::3] = bgra[0::4]
    row = width * 3
    scanlines = b"".join(
        b"\x00" + rgb[y * row:(y + 1) * row] for y in range(height))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(scanlines, 9)) + chunk(b"IEND", b""))


def crop_bgra(bgra: bytes, width: int, x: int, y: int, w: int, h: int) -> bytes:
    """Cut the w x h rectangle at (x, y) out of a top-down BGRA buffer."""
    stride = width * 4
    if x < 0 or y < 0 or w <= 0 or h <= 0 or x + w > width or (y + h) * stride > len(bgra):
        raise ValueError(f"rectangle {w}x{h} at ({x},{y}) is outside a {width}-pixel-wide buffer")
    out = bytearray(w * h * 4)
    for row in range(h):
        start = (y + row) * stride + x * 4
        out[row * w * 4:(row + 1) * w * 4] = bgra[start:start + w * 4]
    return bytes(out)


def distinct_colours(bgra: bytes, sample: int = 4096) -> int:
    """Count distinct colours in a spread-out sample of a BGRA buffer."""
    pixels = len(bgra) // 4
    step = max(1, pixels // sample)
    return len({bgra[i * 4:i * 4 + 3] for i in range(0, pixels, step)})


def normalize_text(text: str) -> str:
    """Clipboard text as file text: every line ending becomes LF."""
    return text.replace("\r\n", "\n").replace("\r", "\n")


def text_stats(text: str) -> dict:
    """What a transcript builder needs to know about the text it was given."""
    unusual = sorted({ch for ch in text if ord(ch) < 32 and ch not in "\n\t"}
                     | {ch for ch in text if ord(ch) > 126})
    return {
        "characters": len(text),
        "lines": text.count("\n") + (0 if text.endswith("\n") or not text else 1),
        "nonAsciiCharacters": sum(ord(ch) > 126 for ch in text),
        "unusualCodepoints": [f"U+{ord(ch):04X}" for ch in unusual[:16]],
    }


# --- Windows bindings -----------------------------------------------------


class _BitmapInfoHeader(ctypes.Structure):
    _fields_ = [
        ("size", wintypes.DWORD), ("width", wintypes.LONG),
        ("height", wintypes.LONG), ("planes", wintypes.WORD),
        ("bitCount", wintypes.WORD), ("compression", wintypes.DWORD),
        ("sizeImage", wintypes.DWORD), ("xPelsPerMeter", wintypes.LONG),
        ("yPelsPerMeter", wintypes.LONG), ("clrUsed", wintypes.DWORD),
        ("clrImportant", wintypes.DWORD),
    ]


class _BitmapInfo(ctypes.Structure):
    _fields_ = [("header", _BitmapInfoHeader), ("colors", wintypes.DWORD * 3)]


class _MonitorInfo(ctypes.Structure):
    _fields_ = [
        ("size", wintypes.DWORD), ("monitor", wintypes.RECT),
        ("work", wintypes.RECT), ("flags", wintypes.DWORD),
    ]


def _rect(rect: wintypes.RECT) -> dict:
    return {"left": rect.left, "top": rect.top,
            "right": rect.right, "bottom": rect.bottom}


class _Win32:
    """The few Win32 calls a capture needs, bound once per process."""

    def __init__(self) -> None:
        self.user32 = ctypes.WinDLL("user32", use_last_error=True)
        self.gdi32 = ctypes.WinDLL("gdi32", use_last_error=True)
        self.kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        try:
            self.dwmapi = ctypes.WinDLL("dwmapi")
        except OSError:
            self.dwmapi = None
        self._bind()
        self.dpi_aware = self._make_dpi_aware()

    def _bind(self) -> None:
        u, g, k = self.user32, self.gdi32, self.kernel32
        c_int, c_void_p = ctypes.c_int, ctypes.c_void_p
        u.SetProcessDpiAwarenessContext.argtypes = [c_void_p]
        u.SetProcessDpiAwarenessContext.restype = wintypes.BOOL
        u.SetProcessDPIAware.restype = wintypes.BOOL
        u.GetSystemMetrics.argtypes = [c_int]
        u.GetSystemMetrics.restype = c_int
        u.GetForegroundWindow.restype = wintypes.HWND
        u.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, c_int]
        u.GetWindowTextW.restype = c_int
        u.GetClassNameW.argtypes = [wintypes.HWND, wintypes.LPWSTR, c_int]
        u.GetClassNameW.restype = c_int
        u.IsWindowVisible.argtypes = [wintypes.HWND]
        u.IsWindowVisible.restype = wintypes.BOOL
        u.IsIconic.argtypes = [wintypes.HWND]
        u.IsIconic.restype = wintypes.BOOL
        u.GetWindowRect.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.RECT)]
        u.GetWindowRect.restype = wintypes.BOOL
        u.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
        u.GetWindowThreadProcessId.restype = wintypes.DWORD
        u.MonitorFromWindow.argtypes = [wintypes.HWND, wintypes.DWORD]
        u.MonitorFromWindow.restype = wintypes.HWND
        u.GetMonitorInfoW.argtypes = [wintypes.HWND, ctypes.POINTER(_MonitorInfo)]
        u.GetMonitorInfoW.restype = wintypes.BOOL
        u.GetDC.argtypes = [wintypes.HWND]
        u.GetDC.restype = wintypes.HDC
        u.ReleaseDC.argtypes = [wintypes.HWND, wintypes.HDC]
        u.ReleaseDC.restype = c_int
        u.PrintWindow.argtypes = [wintypes.HWND, wintypes.HDC, wintypes.UINT]
        u.PrintWindow.restype = wintypes.BOOL
        u.OpenClipboard.argtypes = [wintypes.HWND]
        u.OpenClipboard.restype = wintypes.BOOL
        u.GetClipboardData.argtypes = [wintypes.UINT]
        u.GetClipboardData.restype = wintypes.HANDLE
        u.CloseClipboard.argtypes = []
        u.CloseClipboard.restype = wintypes.BOOL
        u.EnumWindows.argtypes = [self._enum_proc_type(), wintypes.LPARAM]
        u.EnumWindows.restype = wintypes.BOOL
        g.CreateCompatibleDC.argtypes = [wintypes.HDC]
        g.CreateCompatibleDC.restype = wintypes.HDC
        g.CreateCompatibleBitmap.argtypes = [wintypes.HDC, c_int, c_int]
        g.CreateCompatibleBitmap.restype = wintypes.HBITMAP
        g.SelectObject.argtypes = [wintypes.HDC, wintypes.HGDIOBJ]
        g.SelectObject.restype = wintypes.HGDIOBJ
        g.BitBlt.argtypes = [wintypes.HDC, c_int, c_int, c_int, c_int,
                             wintypes.HDC, c_int, c_int, wintypes.DWORD]
        g.BitBlt.restype = wintypes.BOOL
        g.GetDIBits.argtypes = [wintypes.HDC, wintypes.HBITMAP, wintypes.UINT,
                                wintypes.UINT, c_void_p,
                                ctypes.POINTER(_BitmapInfo), wintypes.UINT]
        g.GetDIBits.restype = c_int
        g.DeleteObject.argtypes = [wintypes.HGDIOBJ]
        g.DeleteObject.restype = wintypes.BOOL
        g.DeleteDC.argtypes = [wintypes.HDC]
        g.DeleteDC.restype = wintypes.BOOL
        k.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
        k.OpenProcess.restype = wintypes.HANDLE
        k.QueryFullProcessImageNameW.argtypes = [
            wintypes.HANDLE, wintypes.DWORD, wintypes.LPWSTR,
            ctypes.POINTER(wintypes.DWORD)]
        k.QueryFullProcessImageNameW.restype = wintypes.BOOL
        k.CloseHandle.argtypes = [wintypes.HANDLE]
        k.CloseHandle.restype = wintypes.BOOL
        k.GlobalLock.argtypes = [wintypes.HGLOBAL]
        k.GlobalLock.restype = c_void_p
        k.GlobalUnlock.argtypes = [wintypes.HGLOBAL]
        k.GlobalUnlock.restype = wintypes.BOOL
        u.EmptyClipboard.argtypes = []
        u.EmptyClipboard.restype = wintypes.BOOL
        u.SetClipboardData.argtypes = [wintypes.UINT, wintypes.HANDLE]
        u.SetClipboardData.restype = wintypes.HANDLE
        k.GlobalAlloc.argtypes = [wintypes.UINT, ctypes.c_size_t]
        k.GlobalAlloc.restype = wintypes.HGLOBAL
        k.GlobalFree.argtypes = [wintypes.HGLOBAL]
        k.GlobalFree.restype = wintypes.HGLOBAL
        if self.dwmapi is not None:
            self.dwmapi.DwmGetWindowAttribute.argtypes = [
                wintypes.HWND, wintypes.DWORD, c_void_p, wintypes.DWORD]
            self.dwmapi.DwmGetWindowAttribute.restype = ctypes.c_long

    @staticmethod
    def _enum_proc_type():
        return ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

    def _make_dpi_aware(self) -> bool:
        """Ask for real pixels. Must run before any window rectangle is read."""
        if self.user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4)):
            return True
        try:
            if ctypes.WinDLL("shcore").SetProcessDpiAwareness(2) == 0:
                return True
        except (OSError, AttributeError):
            pass
        return bool(self.user32.SetProcessDPIAware())

    def screen(self) -> dict:
        width = self.user32.GetSystemMetrics(0)
        height = self.user32.GetSystemMetrics(1)
        return {"width": width, "height": height, "realPixels": self.dpi_aware}

    def _image_name(self, hwnd) -> str | None:
        pid = wintypes.DWORD()
        self.user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        process = self.kernel32.OpenProcess(
            PROCESS_QUERY_LIMITED_INFORMATION, False, pid)
        if not process:
            return None
        try:
            buffer = ctypes.create_unicode_buffer(1024)
            size = wintypes.DWORD(len(buffer))
            if not self.kernel32.QueryFullProcessImageNameW(
                    process, 0, buffer, ctypes.byref(size)):
                return None
            return buffer.value
        finally:
            self.kernel32.CloseHandle(process)

    def _frame(self, hwnd, rect: wintypes.RECT) -> dict:
        """The part of the window rectangle that is actually on screen."""
        frame = wintypes.RECT()
        if self.dwmapi is not None:
            result = self.dwmapi.DwmGetWindowAttribute(
                hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, ctypes.byref(frame),
                ctypes.sizeof(frame))
            if result == 0 and frame.right > frame.left and frame.bottom > frame.top:
                return _rect(frame)
        return _rect(rect)

    def windows(self, exe: str = PACKET_TRACER_EXE) -> list[dict]:
        """Top-level windows of the running processes whose image is `exe`."""
        found: list[dict] = []

        def visit(hwnd, _lparam):
            image = self._image_name(hwnd)
            if image is None or os.path.basename(image).lower() != exe:
                return True
            title = ctypes.create_unicode_buffer(512)
            cls = ctypes.create_unicode_buffer(256)
            self.user32.GetWindowTextW(hwnd, title, len(title))
            self.user32.GetClassNameW(hwnd, cls, len(cls))
            rect = wintypes.RECT()
            if not self.user32.GetWindowRect(hwnd, ctypes.byref(rect)):
                return True
            found.append({
                "hwnd": hwnd,
                "title": title.value,
                "class": cls.value,
                "visible": bool(self.user32.IsWindowVisible(hwnd)),
                "minimized": bool(self.user32.IsIconic(hwnd)),
                "foreground": self.user32.GetForegroundWindow() == hwnd,
                "rect": _rect(rect),
                "frame": self._frame(hwnd, rect),
            })
            return True

        self.user32.EnumWindows(self._enum_proc_type()(visit), 0)
        return found

    def capture(self, hwnd: int, method: str) -> tuple[bytes, int, int, str]:
        """The visible part of window `hwnd` as (BGRA pixels, width, height, method)."""
        if method not in ("auto", "screen", "printwindow"):
            raise CaptureError(f"unknown capture method {method!r}")
        rect = wintypes.RECT()
        if not self.user32.GetWindowRect(hwnd, ctypes.byref(rect)):
            raise CaptureError(f"window {hwnd} is gone (Win32 error {ctypes.get_last_error()})")
        frame = self._frame(hwnd, rect)
        width, height = frame["right"] - frame["left"], frame["bottom"] - frame["top"]
        failures: list[str] = []
        # Rendering the window itself works while it is covered. Copying the
        # screen is only an explicit opt-in, because it records whatever else
        # is in front of the window.
        attempts = [method] if method in ("screen", "printwindow") else ["printwindow"]
        for attempt in attempts:
            try:
                if attempt == "screen":
                    x, y = frame["left"], frame["top"]
                    pixels = self._surface(width, height, lambda target, source: self.gdi32.BitBlt(
                        target, 0, 0, width, height, source, x, y, SRCCOPY))
                else:
                    full_w, full_h = rect.right - rect.left, rect.bottom - rect.top
                    raw = self._surface(full_w, full_h, lambda target, _source: self.user32.PrintWindow(
                        hwnd, target, PW_RENDERFULLCONTENT))
                    pixels = crop_bgra(raw, full_w, frame["left"] - rect.left,
                                       frame["top"] - rect.top, width, height)
            except CaptureError as error:
                failures.append(f"{attempt}: {error}")
                continue
            if distinct_colours(pixels) <= BLANK_COLOURS:
                failures.append(f"{attempt}: blank surface")
                continue
            return pixels, width, height, attempt
        raise CaptureError("could not capture the window: " + "; ".join(failures))

    def _surface(self, width: int, height: int, draw) -> bytes:
        """A w x h 32-bit surface that `draw(target, screen)` paints, as BGRA."""
        screen = self.user32.GetDC(None)
        if not screen:
            raise CaptureError(f"no screen device context (Win32 error {ctypes.get_last_error()})")
        memory = bitmap = None
        try:
            memory = self.gdi32.CreateCompatibleDC(screen)
            bitmap = self.gdi32.CreateCompatibleBitmap(screen, width, height)
            previous = self.gdi32.SelectObject(memory, bitmap)
            if not draw(memory, screen):
                raise CaptureError(
                    f"drawing into the capture surface failed (Win32 error {ctypes.get_last_error()})")
            self.gdi32.GdiFlush()
            self.gdi32.SelectObject(memory, previous)
            info = _BitmapInfo()
            info.header.size = ctypes.sizeof(_BitmapInfoHeader)
            info.header.width = width
            info.header.height = -height  # negative: top-down rows
            info.header.planes = 1
            info.header.bitCount = 32
            pixels = ctypes.create_string_buffer(width * height * 4)
            if self.gdi32.GetDIBits(memory, bitmap, 0, height, pixels,
                                    ctypes.byref(info), 0) != height:
                raise CaptureError("reading the capture surface failed")
            return pixels.raw
        finally:
            if bitmap:
                self.gdi32.DeleteObject(bitmap)
            if memory:
                self.gdi32.DeleteDC(memory)
            self.user32.ReleaseDC(None, screen)

    def clipboard_text(self, retries: int = 20, delay: float = 0.05) -> str:
        """The clipboard's Unicode text, verbatim apart from line endings."""
        for _ in range(retries):
            if self.user32.OpenClipboard(None):
                break
            time.sleep(delay)
        else:
            raise CaptureError("the clipboard is held by another application")
        try:
            handle = self.user32.GetClipboardData(CF_UNICODETEXT)
            if not handle:
                raise CaptureError("the clipboard holds no text")
            address = self.kernel32.GlobalLock(handle)
            if not address:
                raise CaptureError("the clipboard text is locked")
            try:
                return ctypes.wstring_at(address)
            finally:
                self.kernel32.GlobalUnlock(handle)
        finally:
            self.user32.CloseClipboard()

    def set_clipboard_text(self, text: str, retries: int = 20, delay: float = 0.05) -> None:
        """Replace the clipboard's text with `text` (any previous content is lost)."""
        data = (text + "\0").encode("utf-16-le")
        for _ in range(retries):
            if self.user32.OpenClipboard(None):
                break
            time.sleep(delay)
        else:
            raise CaptureError("the clipboard is held by another application")
        handle = None
        try:
            handle = self.kernel32.GlobalAlloc(GMEM_MOVEABLE, len(data))
            if not handle:
                raise CaptureError("could not allocate clipboard memory")
            address = self.kernel32.GlobalLock(handle)
            if not address:
                raise CaptureError("could not lock the clipboard memory")
            try:
                ctypes.memmove(address, data, len(data))
            finally:
                self.kernel32.GlobalUnlock(handle)
            self.user32.EmptyClipboard()
            if not self.user32.SetClipboardData(CF_UNICODETEXT, handle):
                raise CaptureError(
                    f"could not set the clipboard text (Win32 error {ctypes.get_last_error()})")
            handle = None  # the system owns the memory from here on
        finally:
            if handle:
                self.kernel32.GlobalFree(handle)
            self.user32.CloseClipboard()


_WIN32: _Win32 | None = None


def _win32() -> _Win32:
    if os.name != "nt":
        raise CaptureError("this command needs a Windows session")
    global _WIN32
    if _WIN32 is None:
        _WIN32 = _Win32()
    return _WIN32


# --- Commands -------------------------------------------------------------


def _pick_window(windows: list[dict], title: str | None, hwnd: int | None) -> dict:
    visible = [w for w in windows if w["visible"] and not w["minimized"]]
    if not visible:
        raise CaptureError("Packet Tracer has no visible window to capture")
    if hwnd is not None:
        for window in visible:
            if window["hwnd"] == hwnd:
                return window
        raise CaptureError(f"window {hwnd} is not a visible Packet Tracer window")
    if title:
        wanted = title.lower()
        matches = [w for w in visible if wanted in w["title"].lower()]
        if not matches:
            raise CaptureError(
                "no Packet Tracer window titled like "
                f"{title!r}; open windows: {[w['title'] for w in visible]}")
        return max(matches, key=_area)
    return max(visible, key=_area)


def _area(window: dict) -> int:
    frame = window["frame"]
    return (frame["right"] - frame["left"]) * (frame["bottom"] - frame["top"])


def _write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def command_info() -> dict:
    if os.name != "nt":
        return {"os": f"{sys.platform} (not Windows)", "python": sys.version.split()[0],
                "packetTracer": {"running": False}}
    win = _win32()
    windows = win.windows()
    return {
        "os": f"Windows {sys.getwindowsversion().major}.{sys.getwindowsversion().build}",
        "python": sys.version.split()[0],
        "screen": win.screen(),
        "packetTracer": {
            "running": bool(windows),
            "windows": [{"title": w["title"], "class": w["class"],
                         "frame": w["frame"]} for w in windows],
        },
    }


def command_windows() -> list[dict]:
    return _win32().windows()


def command_shot(out: Path, title: str | None, hwnd: int | None, method: str) -> dict:
    win = _win32()
    window = _pick_window(win.windows(), title, hwnd)
    if method == "screen" and not window["foreground"]:
        raise CaptureError(
            f"{window['title'] or 'the window'} is not in front, so a screen copy "
            "would record whatever covers it. Use the default method, or bring "
            "the window to the front first.")
    pixels, width, height, used = win.capture(window["hwnd"], method)
    _write(out, encode_png(pixels, width, height))
    return {"out": str(out), "width": width, "height": height, "method": used,
            "window": {"title": window["title"], "class": window["class"],
                       "frame": window["frame"]}}


def command_clipboard(out: Path) -> dict:
    text = normalize_text(_win32().clipboard_text())
    if not text:
        raise CaptureError("the clipboard text is empty")
    _write(out, text.encode("utf-8"))
    return {"out": str(out), **text_stats(text)}


def command_put(source: Path) -> dict:
    """A UTF-8 file onto the clipboard, verbatim apart from line endings."""
    try:
        text = source.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        raise CaptureError(f"could not read {source}: {error}") from None
    if not text:
        raise CaptureError(f"{source} is empty")
    text = normalize_text(text)
    _win32().set_clipboard_text(text)
    return {"source": str(source), **text_stats(text)}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("info", help="environment and Packet Tracer window summary")
    commands.add_parser("windows", help="list Packet Tracer's top-level windows")
    shot = commands.add_parser("shot", help="capture a Packet Tracer window as PNG")
    shot.add_argument("--out", type=Path, required=True)
    shot.add_argument("--title", help="capture the window whose title contains this")
    shot.add_argument("--hwnd", type=int, help="capture the window with this handle")
    shot.add_argument("--method", choices=("auto", "screen", "printwindow"), default="auto")
    clipboard = commands.add_parser("clipboard", help="save the clipboard text as UTF-8")
    clipboard.add_argument("--out", type=Path, required=True)
    put = commands.add_parser("put", help="replace the clipboard text with a UTF-8 file")
    put.add_argument("--in", dest="source", type=Path, required=True)
    args = parser.parse_args(argv)
    try:
        if args.command == "info":
            result: object = command_info()
        elif args.command == "windows":
            result = command_windows()
        elif args.command == "shot":
            result = command_shot(args.out, args.title, args.hwnd, args.method)
        elif args.command == "put":
            result = command_put(args.source)
        else:
            result = command_clipboard(args.out)
    except CaptureError as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2, ensure_ascii=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
