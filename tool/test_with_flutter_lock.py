"""tool/with_flutter_lock.ps1: run one command, pass its arguments through.

The wrapper exists because two Flutter commands in one working tree crash
each other (``PathAccessException`` on ``sqlite3.dll``). Three properties
make it safe to put between a developer and ``flutter``, and they are pinned
here:

* every argument reaches the command exactly as typed;
* the exit code of the command is the exit code of the wrapper;
* a second invocation waits for the first to finish.

The first one is not hypothetical. The wrapper used to declare
``[CmdletBinding()]``, which makes PowerShell's common parameters available,
and ``--debug`` on the command line was then bound to ``-Debug`` instead of
being passed on. ``flutter build apk --debug`` through the wrapper ran a
RELEASE build and reported success.

These tests need PowerShell, so they skip where it is absent.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
WRAPPER = ROOT / "tool" / "with_flutter_lock.ps1"

POWERSHELL = shutil.which("powershell") or shutil.which("pwsh")

pytestmark = pytest.mark.skipif(
    POWERSHELL is None, reason="PowerShell is not installed")


def _run(args: list[str], timeout: float = 60.0, env: dict | None = None):
    return subprocess.run(
        [POWERSHELL, "-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass",
         "-File", str(WRAPPER), *args],
        capture_output=True, text=True, timeout=timeout, cwd=str(ROOT),
        env=env,
    )


@pytest.fixture
def echo_args(tmp_path):
    """A command that prints its arguments one per line, then exits 7."""
    script = tmp_path / "echo_args.py"
    script.write_text(
        "import sys\n"
        "for a in sys.argv[1:]:\n"
        "    print('ARG:' + a)\n"
        "sys.exit(7)\n",
        encoding="utf-8")
    return str(script)


def _lines(result):
    return [line[4:] for line in result.stdout.splitlines()
            if line.startswith("ARG:")]


def test_every_flag_reaches_the_command_as_typed(echo_args):
    flags = ["build", "apk", "--debug", "--split-per-abi", "--verbose",
             "--version", "--coverage", "-r", "x", "--set-exit-if-changed"]
    result = _run([sys.executable, echo_args, *flags])
    assert result.returncode == 7, result.stderr
    assert _lines(result) == flags


@pytest.mark.parametrize("flag", ["--debug", "--verbose", "--version"])
def test_the_flags_that_powershell_claims_for_itself_survive(echo_args, flag):
    # -Debug, -Verbose and -Version are parameters of PowerShell itself.
    result = _run([sys.executable, echo_args, flag])
    assert _lines(result) == [flag]


def test_the_exit_code_of_the_command_is_the_exit_code_of_the_wrapper(
        echo_args):
    assert _run([sys.executable, echo_args]).returncode == 7


def test_a_command_that_succeeds_exits_zero(tmp_path):
    ok = tmp_path / "ok.py"
    ok.write_text("print('fine')\n", encoding="utf-8")
    result = _run([sys.executable, str(ok)])
    assert result.returncode == 0, result.stderr
    assert "fine" in result.stdout


def test_no_command_is_a_usage_error():
    result = _run([])
    assert result.returncode == 2
    assert "Usage" in result.stdout + result.stderr


def test_an_unknown_command_fails_instead_of_exiting_zero():
    result = _run(["definitely-not-a-command-on-path-xyz", "arg"])
    assert result.returncode != 0


# Two little commands for the serialisation tests. Each takes the path of a
# text file and appends one line to it through pathlib.
_SLOW = """import sys, time
from pathlib import Path
Path(sys.argv[1]).write_text('first started\\n')
time.sleep(3)
p = Path(sys.argv[1])
p.write_text(p.read_text() + 'first finished\\n')
"""
_QUICK = """import sys
from pathlib import Path
p = Path(sys.argv[1])
p.write_text(p.read_text() + 'second started\\n')
"""


def _write(tmp_path: Path, name: str, source: str) -> str:
    script = tmp_path / name
    script.write_text(source, encoding="utf-8")
    return str(script)


def test_a_second_invocation_waits_for_the_first(tmp_path):
    # The whole point of the wrapper: one at a time per working tree. The
    # first command holds the lock for three seconds; the second must not
    # start until the first has released it. If it did start early, its line
    # would be written before the first command's, and the order would show.
    log = tmp_path / "order.txt"
    log.write_text("", encoding="utf-8")
    slow = _write(tmp_path, "first.py", _SLOW)
    quick = _write(tmp_path, "second.py", _QUICK)
    results = {}

    def run(name, script, env=None):
        results[name] = _run([sys.executable, script, str(log)], env=env)

    threads = [threading.Thread(target=run, args=("first", slow)),
               threading.Thread(target=run, args=("second", quick))]
    threads[0].start()
    time.sleep(0.5)  # the first has the lock by now
    threads[1].start()
    for t in threads:
        t.join(60)
    assert all(r.returncode == 0 for r in results.values()), results
    assert log.read_text(encoding="utf-8").splitlines() == [
        "first started", "first finished", "second started"]


def test_the_wait_can_be_bounded(tmp_path):
    # A stuck command must not wait forever. The wait is set through the
    # environment, because a script parameter would be one more token that
    # PowerShell could bind instead of passing on.
    log = tmp_path / "order.txt"
    log.write_text("", encoding="utf-8")
    slow = _write(tmp_path, "first.py", _SLOW)
    quick = _write(tmp_path, "second.py", _QUICK)
    results = {}

    def run(name, script, env=None):
        results[name] = _run([sys.executable, script, str(log)], env=env)

    impatient = dict(os.environ, NETBUILDER_FLUTTER_LOCK_WAIT_SECONDS="1")
    threads = [threading.Thread(target=run, args=("first", slow)),
               threading.Thread(target=run, args=("second", quick, impatient))]
    threads[0].start()
    time.sleep(0.5)
    threads[1].start()
    for t in threads:
        t.join(60)
    assert results["first"].returncode == 0
    assert results["second"].returncode != 0
    assert "held" in results["second"].stdout + results["second"].stderr
    assert log.read_text(encoding="utf-8").splitlines() == [
        "first started", "first finished"]
