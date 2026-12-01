"""End-to-end: the start menu's search in the real Minflair, on toile's end-to-end bench (toile's
tests/nested/e2e.py: a sandboxed nested Toile session, its HOME an empty folder of the bench).

    TOILE=~/Projets/toile-beta python3 -I tests/toile/e2e_start_search.py [-k SUBSTRING]

TOILE: the toile tree (built: build/toile.so). VKEYBOARD / VPOINTER: the virtual devices (default
the tree's .build/). Fixture files are made in the bench's own HOME before the session starts:
nothing of the user's is indexed, read or opened. xdg-open is a stand-in (first on PATH) that
writes what it was given into the bench folder.

Checked: nothing indexed at rest (menu shown, nothing typed); typing in the menu indexes the XDG
user folders (hidden files out, links listed not followed, 0600); Enter opens the best file,
Ctrl + Enter its folder, the arrows pick another; Escape closes; folders chosen in the settings
file; file search turned off; the settings page opens from the menu's action; no QML error."""
import json
import os
import stat
import subprocess
import sys
import tempfile
import time
import traceback
from pathlib import Path

MINFLAIR = Path(__file__).resolve().parents[2]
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

# evdev codes.
KEYS = {c: k for c, k in zip("qwertyuiop", range(16, 26))}
KEYS.update({c: k for c, k in zip("asdfghjkl", range(30, 39))})
KEYS.update({c: k for c, k in zip("zxcvbnm", range(44, 51))})
KEYS.update({str(d): 1 + d if d else 11 for d in range(10)})
KEYS[" "] = 57
KEYS["-"] = 12
ENTER, DOWN, ESC, LEFTCTRL, LEFTALT, KEY_D = 28, 108, 1, 29, 56, 32

FIXTURES = [
    "Documents/rapport-annuel-2024.pdf",
    "Documents/Projets/zorglub-a.txt",
    "Documents/Projets/zorglub-b.txt",
    "Documents/.secret/rapport-cache.txt",
    "Documents/.rapport-cache.txt",
    "Images/vacances-plage.jpg",
    "Autre/rapport-ailleurs.txt",
    "Projets/rapport-projet.md",
]


class SearchBench(e2e.Bench):
    """The bench, its HOME filled before the session starts, and xdg-open a stand-in."""

    def __init__(self, config=None):
        super().__init__(MINFLAIR)
        self.config = config

    def _start(self):
        real = tempfile.mkdtemp

        def mkdtemp(*a, **k):
            d = Path(real(*a, **k))
            home = d / "home"
            for f in FIXTURES:
                p = home / f
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text("x")
            (home / "Documents" / "boucle").symlink_to(home / "Documents")
            (home / "Documents" / "dehors").symlink_to(home / "Autre")
            if self.config is not None:
                cache = home / ".cache" / "quickshell"
                cache.mkdir(parents=True)
                (cache / "start_search.json").write_text(json.dumps(self.config(home)))
            fake = d / "fakebin"
            fake.mkdir()
            (fake / "xdg-open").write_text(f'#!/bin/sh\nprintf "%s\\n" "$#:$*" >> "{d}/xdg-open.log"\n')
            (fake / "xdg-open").chmod(0o755)
            os.environ["PATH"] = f"{fake}:{self._path}"
            return str(d)

        self._path = os.environ["PATH"]
        tempfile.mkdtemp = mkdtemp
        try:
            return super()._start()
        finally:
            tempfile.mkdtemp = real
            os.environ["PATH"] = self._path

    @property
    def home(self) -> Path:
        return self.tmp / "home"

    @property
    def index(self) -> Path:
        return self.home / ".cache" / "quickshell" / "start_search_index.json"

    def opened(self) -> list[str]:
        try:
            return (self.tmp / "xdg-open.log").read_text().splitlines()
        except FileNotFoundError:
            return []

    def type(self, text: str) -> None:
        cmds = []
        for c in text:
            cmds += [f"down {KEYS[c]}", "sleep 20", f"up {KEYS[c]}", "sleep 25"]
        self.keys(*cmds)

    def tap(self, code: int, *mods: int) -> None:
        cmds = [f"down {m}" for m in mods] + ["sleep 30", f"down {code}", "sleep 40", f"up {code}", "sleep 20"]
        cmds += [f"up {m}" for m in reversed(mods)]
        self.keys(*cmds)

    def open_menu(self) -> None:
        self.tap(KEY_D, LEFTCTRL, LEFTALT)  # Minflair's CTRL + ALT + D
        time.sleep(0.8)

    def shot(self, name: str) -> None:
        if os.environ.get("E2E_SHOTS"):
            out = Path(os.environ["E2E_SHOTS"]) / f"{name}.png"
            env = dict(os.environ, WAYLAND_DISPLAY=self.wl_socket)
            subprocess.run(["grim", "-t", "png", str(out)], env=env, timeout=20)

    def qml_errors(self) -> list[str]:
        words = ("start_search", "StartSearch", "StartResult", "FileSearch", "SearchSettings", "DashboardContent")
        return [line for line in self.shell_log() if any(w in line for w in words)
                and any(e in line for e in ("Error", "error", "TypeError", "ReferenceError", "Unable", "Cannot", "WARN"))]


def test_menu_search_opens_files():
    with SearchBench() as hy:
        h = hy.home
        time.sleep(1.0)
        assert not hy.index.exists(), "indexed at rest"
        hy.open_menu()
        hy.shot("1-menu")
        time.sleep(1.0)
        assert not hy.index.exists(), "indexed by opening the menu, before anything was typed"

        # Typing: the index is made (XDG folders: Documents, Images; not Autre, not Projets).
        hy.type("rapport")
        assert wait_for(hy.index.exists, 8), ("no index", hy.qml_errors())
        time.sleep(0.5)
        hy.shot("2-rapport")
        assert stat.S_IMODE(hy.index.stat().st_mode) == 0o600
        doc = json.loads(hy.index.read_text())
        assert doc["roots"] == [f"{h}/Documents", f"{h}/Images"], doc["roots"]
        entries = set(doc["entries"])
        assert f"{h}/Documents/rapport-annuel-2024.pdf" in entries, entries
        assert f"{h}/Images/vacances-plage.jpg" in entries
        assert f"{h}/Documents/boucle" in entries and f"{h}/Documents/dehors" in entries, "links listed"
        assert not any(".secret" in e or "/." in e or "boucle/" in e or "dehors/" in e or "Autre/" in e for e in entries), entries

        # Enter: the best result, the file, with xdg-open (one argument).
        hy.tap(ENTER)
        assert wait_for(lambda: hy.opened() == [f"1:{h}/Documents/rapport-annuel-2024.pdf"], 4), hy.opened()

        # Ctrl + Enter: the folder holding the best file.
        hy.open_menu()
        hy.type("vacances")
        time.sleep(0.4)
        hy.tap(ENTER, LEFTCTRL)
        assert wait_for(lambda: hy.opened()[-1:] == [f"1:{h}/Images"], 4), hy.opened()

        # The arrows: Down to the first result, Down again to the next; Enter.
        hy.open_menu()
        hy.type("zorglub")
        time.sleep(0.4)
        hy.shot("3-zorglub")
        hy.tap(DOWN)
        hy.tap(DOWN)
        hy.tap(ENTER)
        assert wait_for(lambda: hy.opened()[-1:] == [f"1:{h}/Documents/Projets/zorglub-b.txt"], 4), hy.opened()

        # Escape with text clears it (the menu stays, the field keeps the keyboard).
        hy.open_menu()
        hy.type("zorglub")
        hy.tap(ESC)
        time.sleep(0.4)
        hy.type("rapport")
        time.sleep(0.4)
        hy.tap(ENTER)
        assert wait_for(lambda: hy.opened()[-1:] == [f"1:{h}/Documents/rapport-annuel-2024.pdf"], 4), hy.opened()

        # Escape with none closes: what is typed after goes nowhere.
        n = len(hy.opened())
        hy.open_menu()
        hy.type("rapport")
        hy.tap(ESC)
        hy.tap(ESC)
        time.sleep(0.6)
        hy.type("rapport")
        hy.tap(ENTER)
        time.sleep(1.0)
        assert len(hy.opened()) == n, hy.opened()

        # The settings page, from the menu's action (its sentence, typed).
        hy.open_menu()
        hy.type("dossiers indexes")
        time.sleep(0.4)
        hy.shot("4-action")
        hy.tap(ENTER)
        time.sleep(2.0)
        hy.shot("5-settings")
        assert not (h / ".cache" / "quickshell" / "start_search.json").exists(), "the settings file written without a change"
        assert hy.qml_errors() == [], hy.qml_errors()
        assert hy.alive()


def test_folders_from_the_settings_file():
    with SearchBench(config=lambda home: {"version": 1, "files": True, "roots": [f"{home}/Projets", f"{home}/Autre"]}) as hy:
        h = hy.home
        hy.open_menu()
        hy.type("rapport")
        assert wait_for(hy.index.exists, 8), ("no index", hy.qml_errors())
        doc = json.loads(hy.index.read_text())
        assert doc["roots"] == [f"{h}/Projets", f"{h}/Autre"], doc["roots"]
        assert sorted(doc["entries"]) == [f"{h}/Autre/rapport-ailleurs.txt", f"{h}/Projets/rapport-projet.md"], doc["entries"]
        time.sleep(0.4)
        hy.shot("6-custom")
        hy.tap(ENTER)
        assert wait_for(lambda: len(hy.opened()) == 1, 4), hy.opened()
        assert hy.opened()[0] in (f"1:{h}/Autre/rapport-ailleurs.txt", f"1:{h}/Projets/rapport-projet.md"), hy.opened()
        assert hy.qml_errors() == [], hy.qml_errors()


def test_file_search_off():
    with SearchBench(config=lambda home: {"version": 1, "files": False, "roots": None}) as hy:
        hy.open_menu()
        hy.type("rapport")
        time.sleep(2.0)
        hy.shot("7-off")
        assert not hy.index.exists(), "indexed while file search is off"
        hy.tap(ESC)
        time.sleep(0.5)
        assert hy.opened() == []
        assert hy.qml_errors() == [], hy.qml_errors()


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
