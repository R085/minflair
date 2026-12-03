"""End-to-end: the real Minflair loads without a QML error, after a hot reload too, and heals from a
hot reload that raced a checkout, on toile's end-to-end bench (toile's tests/nested/e2e.py).

    TOILE=~/Projets/toile-beta python3 -I tests/toile/e2e_shell_log.py [-k SUBSTRING]

MINFLAIR (default: this checkout) is the tree to check. Each test runs on a copy of its
config/quickshell and config/hypr (in /tmp), so a reload can be caused by writing a file without
touching the checkout.

The retours-6 incident: the live shell hot-reloaded while git fast-forwarded its checkout (git
rewrites a file in place: for a moment it is empty or missing). That generation's core singletons
(Constants, AppState) failed to load, the write that completed them landed before Quickshell
watched the files again, and every binding reading them failed, every second, until the next
reload. test_a_reload_racing_a_checkout_heals holds those two files empty until a reload has read
them (its first look, then its load), writes them at once, and wants a final generation that works
and keeps no error coming."""
import ctypes
import os
import re
import shutil
import struct
import sys
import tempfile
import time
import traceback
from pathlib import Path

MINFLAIR = Path(os.environ.get("MINFLAIR") or Path(__file__).resolve().parents[2]).expanduser().resolve()
TOILE = Path(os.environ.get("TOILE") or Path.home() / "Projets" / "toile-beta").expanduser().resolve()
sys.path.insert(0, str(TOILE / "tests" / "nested"))
import e2e  # noqa: E402
import harness  # noqa: E402
from harness import wait_for  # noqa: E402

for name in ("VKEYBOARD", "VPOINTER"):
    if os.environ.get(name):
        setattr(harness, name, Path(os.environ[name]))
        if hasattr(e2e, name):
            setattr(e2e, name, Path(os.environ[name]))

# What a QML error looks like in Quickshell's log (the environment's own warnings, Qt's version,
# pipewire, the portal, are not these).
ERROR = re.compile(r"ReferenceError|TypeError|is not defined|Binding loop|could not be loaded|Unable to assign"
                   r"|Expected token|Cannot read property|Cannot call method|Type \S+ unavailable"
                   r"|Failed to load configuration|Detected function|Minflair: core singletons"
                   r"|HUD.s layers are not in the order")
LOADED = "Configuration Loaded"


class CopyBench(e2e.Bench):
    """The bench on a copy of MINFLAIR's config (the copy is written to cause reloads)."""

    def __init__(self):
        self.copy = Path(tempfile.mkdtemp(prefix="mf-log-", dir="/tmp"))
        for part in ("quickshell", "hypr"):
            shutil.copytree(MINFLAIR / "config" / part, self.copy / "config" / part, symlinks=True)
        super().__init__(self.copy)

    def qs(self) -> Path:
        return self.copy / "config" / "quickshell"

    def qslog(self) -> list[str]:
        return self.log_tail("qs", 200000)

    def __exit__(self, *a):
        try:
            return super().__exit__(*a)
        finally:
            shutil.rmtree(self.copy, ignore_errors=True)


def errors(lines: list[str]) -> list[str]:
    seen = []
    for line in lines:
        if ERROR.search(line):
            key = re.sub(r"^\S+\s+\S+\s+", "", line)[:200]
            if key not in seen:
                seen.append(key)
    return seen


def loads(hy) -> int:
    return sum(1 for line in hy.qslog() if LOADED in line)


def after_last_load(hy) -> list[str]:
    log = hy.qslog()
    last = max((i for i, line in enumerate(log) if LOADED in line), default=-1)
    return log[last + 1:]


def settled(hy, quiet: float = 4.0, timeout: float = 30.0) -> None:
    """Until no new generation came for `quiet` seconds."""
    deadline = time.monotonic() + timeout
    n, since = loads(hy), time.monotonic()
    while time.monotonic() < deadline:
        time.sleep(0.25)
        m = loads(hy)
        if m != n:
            n, since = m, time.monotonic()
        elif time.monotonic() - since >= quiet:
            return
    raise AssertionError("the shell kept reloading")


def hold_empty_through_a_load(hy, files: dict, reads: int = 2, timeout: float = 10.0) -> None:
    """Each file empty until Quickshell has read it `reads` times (inotify: the reload's first look,
    then its load), then its content, written at once: what git leaves for a moment while it
    rewrites a file, read by a reload that began meanwhile, the write that completes it landing
    before Quickshell watches the files again."""
    libc = ctypes.CDLL("libc.so.6", use_errno=True)
    fd = libc.inotify_init1(os.O_NONBLOCK)
    watches = {}
    for path, data in files.items():
        path.write_bytes(b"")
        watches[libc.inotify_add_watch(fd, str(path).encode(), 0x10)] = (path, data)   # IN_CLOSE_NOWRITE
    shell = hy.qs() / "shell.qml"
    shell.write_text(shell.read_text() + "\n// the rest of the checkout\n")     # what starts the reload
    seen, done = {}, set()
    t0 = time.monotonic()
    try:
        while len(done) < len(watches) and time.monotonic() - t0 < timeout:
            try:
                buf = os.read(fd, 4096)
            except BlockingIOError:
                time.sleep(0.0005)
                continue
            i = 0
            while i < len(buf):
                wd, _mask, _cookie, ln = struct.unpack_from("iIII", buf, i)
                i += 16 + ln
                if wd in watches and wd not in done:
                    seen[wd] = seen.get(wd, 0) + 1
                    if seen[wd] >= reads:
                        watches[wd][0].write_bytes(watches[wd][1])
                        done.add(wd)
    finally:
        for wd, (path, data) in watches.items():
            if wd not in done:
                path.write_bytes(data)
        os.close(fd)


def use(hy) -> None:
    """The capsule opens and closes: bindings that read the core singletons run again."""
    capsule = hy.run_dir / "quickshell_capsule"
    for _ in range(2):
        hy.eval(f'hl.plugin.toile.widget_toggle("{capsule}")')
        time.sleep(1.0)
    time.sleep(1.0)


def test_no_qml_error_at_load():
    with CopyBench() as hy:
        settled(hy)
        use(hy)
        assert loads(hy) == 1, hy.qslog()[-20:]
        assert errors(hy.qslog()) == [], errors(hy.qslog())[:20]


def test_no_qml_error_after_a_hot_reload():
    with CopyBench() as hy:
        settled(hy)
        shell = hy.qs() / "shell.qml"
        shell.write_text(shell.read_text() + "\n// a hot reload\n")
        assert wait_for(lambda: loads(hy) >= 2, 15, 0.25), "no hot reload"
        settled(hy)
        use(hy)
        assert errors(after_last_load(hy)) == [], errors(after_last_load(hy))[:20]
        assert errors(hy.qslog()) == [], errors(hy.qslog())[:20]


def hud_layers(hy) -> list:
    """The HUD's Top layers, bottom to top as Hyprland stacks them: (namespace, x, y, w, h)."""
    import json
    out = []
    for mon in json.loads(hy.ctl("-j", "layers")).values():
        for layer in mon["levels"].get("2", []):
            ns = layer["namespace"]
            if ns == "quickshell" or ns.startswith("minflair-"):
                out.append((ns, layer["x"], layer["y"], layer["w"], layer["h"]))
    return out


def test_a_hot_reload_keeps_the_hud_layers():
    # Split T6: the HUD is several Top layers (the top band `quickshell`, the frame's bands, the
    # panels, the minimap, the outside catcher), stacked by their `order` rules. A hot reload keeps
    # the same set, the same sizes and the same order (the reused surfaces and the new ones alike).
    with CopyBench() as hy:
        settled(hy)
        assert wait_for(lambda: any(l[0] == "minflair-frame-bottom" for l in hud_layers(hy)), 10, 0.25), hud_layers(hy)
        time.sleep(2.0)
        before = hud_layers(hy)
        shell = hy.qs() / "shell.qml"
        shell.write_text(shell.read_text() + "\n// a hot reload\n")
        assert wait_for(lambda: loads(hy) >= 2, 15, 0.25), "no hot reload"
        settled(hy)
        assert wait_for(lambda: hud_layers(hy) == before, 10, 0.25), ("the HUD's layers changed", before, hud_layers(hy))
        assert errors(after_last_load(hy)) == [], errors(after_last_load(hy))[:20]


def test_a_reload_racing_a_checkout_heals():
    with CopyBench() as hy:
        settled(hy)
        qs = hy.qs()
        files = {qs / "Core" / "Constants.qml": (qs / "Core" / "Constants.qml").read_bytes(),
                 qs / "Core" / "Services" / "AppState.qml": (qs / "Core" / "Services" / "AppState.qml").read_bytes()}
        hold_empty_through_a_load(hy, files)
        settled(hy, quiet=5.0, timeout=40.0)
        assert all(p.read_bytes() == d for p, d in files.items())
        # The last generation works: its own check found the singletons, and nothing keeps failing
        # (the previous, broken generation may still say something while it is torn down).
        assert not any("Minflair: core singletons" in line for line in after_last_load(hy)), after_last_load(hy)[-5:]
        n = len(hy.qslog())
        use(hy)
        bad = errors(hy.qslog()[n:])
        assert bad == [], f"the shell stayed broken after {loads(hy)} loads: {bad[:12]}"
        assert loads(hy) >= 2


def main():
    args = sys.argv[1:]
    pattern = args[args.index("-k") + 1] if "-k" in args else None
    tests = [v for k, v in globals().items() if k.startswith("test_") and callable(v) and (pattern is None or pattern in k)]
    failed = 0
    for test in tests:
        t0 = time.monotonic()
        try:
            test()
        except Exception as e:
            print(f"FAIL {test.__name__} ({time.monotonic() - t0:.0f} s): {type(e).__name__}: {e}", flush=True)
            if not isinstance(e, AssertionError):
                traceback.print_exc()
            failed += 1
            continue
        print(f"PASS {test.__name__} ({time.monotonic() - t0:.0f} s)", flush=True)
    print(f"{len(tests)} tests, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
