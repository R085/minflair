"""The start menu's file index (config/quickshell/Modules/Dashboard/scripts/start_search.py): what
is listed (hidden files, symbolic links, loops, depth, count, overlapping roots), how it is written
(atomic, 0600, in a 0700 folder; a stopped scan leaves the old one), which files it may touch, and
the XDG user folders by default. Everything in a temporary folder (HOME set there)."""

import importlib.util
import json
import os
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unittest
import unittest.mock
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "config" / "quickshell" / "Modules" / "Dashboard" / "scripts" / "start_search.py"
_spec = importlib.util.spec_from_file_location("start_search", SCRIPT)
S = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(S)


class StartSearchTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.home = Path(self._tmp.name) / "home"
        self.home.mkdir()
        self.cache = self.home / ".cache" / "quickshell"
        self.index = self.cache / "start_search_index.json"
        self.env = dict(os.environ, HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / ".config"))
        self.env.pop("START_SEARCH_MAX_ENTRIES", None)

    def tearDown(self):
        self._tmp.cleanup()

    def run_script(self, *args, env=None):
        return subprocess.run([sys.executable, "-I", str(SCRIPT), *map(str, args)], capture_output=True, text=True,
                              env=env or self.env, timeout=30)

    def tree(self, files):
        for f in files:
            p = self.home / f
            if f.endswith("/"):
                p.mkdir(parents=True, exist_ok=True)
            else:
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text("x")

    def read_index(self):
        return json.loads(self.index.read_text())

    def test_scan_lists_names_skips_hidden_and_generated(self):
        self.tree(["Documents/rapport.pdf", "Documents/Projets/a.txt", "Documents/.secret/b.txt", "Documents/.env",
                   "Documents/app/node_modules/x.js", "Documents/app/__pycache__/x.pyc", "Documents/app/main.py",
                   "Documents/vide/"])
        r = self.run_script("scan", self.index, self.home / "Documents")
        self.assertEqual(r.returncode, 0, r.stderr)
        doc = self.read_index()
        d = str(self.home / "Documents")
        self.assertEqual(doc["version"], 1)
        self.assertEqual(doc["roots"], [d])
        self.assertFalse(doc["truncated"])
        self.assertAlmostEqual(doc["created"] / 1000, time.time(), delta=60)
        self.assertEqual(sorted(doc["entries"]), sorted([
            f"{d}/rapport.pdf", f"{d}/Projets/", f"{d}/Projets/a.txt", f"{d}/app/", f"{d}/app/main.py", f"{d}/vide/"]))
        self.assertEqual(json.loads(r.stdout), {"count": 6, "truncated": False})

    def test_index_is_private_and_atomic(self):
        self.tree(["Documents/a.txt"])
        old = os.umask(0o022)
        try:
            r = self.run_script("scan", self.index, self.home / "Documents")
        finally:
            os.umask(old)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(stat.S_IMODE(self.index.stat().st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(self.cache.stat().st_mode), 0o700)
        self.assertEqual([p.name for p in self.cache.iterdir()], ["start_search_index.json"], "no temporary file left")
        # A second scan replaces it (a new inode: renamed over, never rewritten in place).
        ino = self.index.stat().st_ino
        self.tree(["Documents/b.txt"])
        self.run_script("scan", self.index, self.home / "Documents")
        self.assertNotEqual(self.index.stat().st_ino, ino)
        self.assertEqual(len(self.read_index()["entries"]), 2)
        self.assertEqual(stat.S_IMODE(self.index.stat().st_mode), 0o600)

    def test_symlinks_listed_never_followed_no_loop(self):
        self.tree(["Documents/a/b/c.txt", "Outside/secret.txt"])
        d = self.home / "Documents"
        (d / "a" / "b" / "loop").symlink_to(d / "a")
        (d / "out").symlink_to(self.home / "Outside")
        (d / "dead").symlink_to(self.home / "nowhere")
        r = self.run_script("scan", self.index, d)
        self.assertEqual(r.returncode, 0, r.stderr)
        entries = self.read_index()["entries"]
        self.assertIn(f"{d}/a/b/loop", entries)
        self.assertIn(f"{d}/out", entries)
        self.assertIn(f"{d}/dead", entries)
        self.assertFalse(any("secret" in e or "/loop/" in e for e in entries), entries)

    def test_a_root_that_is_a_link_is_read_with_its_own_path(self):
        self.tree(["Real/doc.txt"])
        (self.home / "Linked").symlink_to(self.home / "Real")
        self.run_script("scan", self.index, self.home / "Linked")
        self.assertEqual(self.read_index()["entries"], [f"{self.home}/Linked/doc.txt"])

    def test_overlapping_roots_read_once(self):
        self.tree(["Documents/a.txt", "Documents/Sub/b.txt"])
        self.run_script("scan", self.index, self.home / "Documents", self.home / "Documents" / "Sub", self.home / "Documents")
        doc = self.read_index()
        self.assertEqual(doc["roots"], [str(self.home / "Documents"), str(self.home / "Documents" / "Sub")])
        self.assertEqual(len(doc["entries"]), len(set(doc["entries"])))
        # Sub, a root of its own, is listed once (read through whichever comes first).
        self.assertEqual(sorted(doc["entries"]), sorted([f"{self.home}/Documents/a.txt", f"{self.home}/Documents/Sub/",
                                                         f"{self.home}/Documents/Sub/b.txt"]))

    def test_depth_and_count_bounded_shallow_first(self):
        deep = "Documents/" + "/".join(f"n{i}" for i in range(12)) + "/deep.txt"
        self.tree([deep] + [f"Documents/f{i:03}.txt" for i in range(30)])
        entries, truncated = S.scan([str(self.home / "Documents")])
        self.assertFalse(truncated)
        self.assertFalse(any(e.endswith("deep.txt") for e in entries))
        self.assertEqual(max(e.rstrip("/").count("/") for e in entries) - str(self.home / "Documents").count("/"), S.MAX_DEPTH)
        entries, truncated = S.scan([str(self.home / "Documents")], max_entries=10)
        self.assertTrue(truncated)
        self.assertEqual(len(entries), 10)
        self.assertTrue(all(e.rstrip("/").count("/") == str(self.home).count("/") + 2 for e in entries), "the shallow ones")
        env = dict(self.env, START_SEARCH_MAX_ENTRIES="5")
        r = self.run_script("scan", self.index, self.home / "Documents", env=env)
        self.assertEqual(json.loads(r.stdout), {"count": 5, "truncated": True})
        # An override can lower a bound, never raise it.
        env = dict(self.env, START_SEARCH_MAX_ENTRIES="999999999")
        self.run_script("scan", self.index, self.home / "Documents", env=env)
        self.assertLessEqual(len(self.read_index()["entries"]), S.MAX_ENTRIES)

    def test_time_bounded(self):
        self.tree([f"Documents/d{i}/x.txt" for i in range(50)])
        entries, truncated = S.scan([str(self.home / "Documents")], max_seconds=0)
        self.assertTrue(truncated)
        self.assertEqual(entries, [])

    def test_odd_names_and_roots_refused(self):
        self.tree(["Documents/ok.txt"])
        d = self.home / "Documents"
        (d / "new\nline.txt").write_text("x")
        os.mkfifo(d / "pipe")
        bad = os.fsencode(str(d)) + b"/caf\xe9.txt"  # Latin-1 on disk
        with open(bad, "w") as f:
            f.write("x")
        r = self.run_script("scan", self.index, d, "relative", "/", "/a/../b", self.home / "missing")
        self.assertEqual(r.returncode, 0, r.stderr)
        doc = self.read_index()
        self.assertEqual(doc["entries"], [f"{d}/ok.txt"])
        self.assertEqual(doc["roots"], [str(d), str(self.home / "missing")])

    def test_names_a_display_could_misread_are_refused(self):
        d = self.home / "Documents"
        self.tree(["Documents/ok.txt"])
        for name in ("facture\u202efdp.exe", "a\u2066b", "a\u200fb", "a\u0085b", "a\u2028b", "a\ufeffb", "a\u200bb"):
            (d / name).write_text("x")
        (d / "caf\u00e9 \u200d\U0001f600.txt").write_text("x")  # accents, a joiner (emoji): kept
        entries, _ = S.scan([str(d)])
        self.assertEqual(sorted(entries), sorted([f"{d}/ok.txt", f"{d}/caf\u00e9 \u200d\U0001f600.txt"]))
        self.assertIsNone(S._clean("/home/u/\u202eevil"))

    def test_bytes_bounded_below_what_the_reader_takes(self):
        self.tree([f"Documents/{'n' * 200}{i:03}.txt" for i in range(40)])
        d = str(self.home / "Documents")
        entries, truncated = S.scan([d], max_bytes=2000)
        self.assertTrue(truncated)
        self.assertLessEqual(len(json.dumps(entries, ensure_ascii=False).encode()), 2000)
        self.assertGreater(len(entries), 0)
        env = dict(self.env, START_SEARCH_MAX_BYTES="3000")
        r = self.run_script("scan", self.index, d, env=env)
        self.assertTrue(json.loads(r.stdout)["truncated"])
        self.assertLessEqual(len(self.index.read_bytes()), 3000 + 200)
        # The writer's bound is below the reader's 8 MB (start_search.js MAX_INDEX_TEXT).
        self.assertLess(S.MAX_BYTES + 4096, 8 * 1024 * 1024)

    def test_a_folder_slow_to_list_is_cut_by_the_timer(self):
        self.tree(["Documents/a.txt", "Documents/slow/b.txt"])
        real = os.scandir

        def slow(path):
            if str(path).endswith("/slow"):
                time.sleep(30)  # a network mount that does not answer
            return real(path)

        t0 = time.monotonic()
        with unittest.mock.patch.object(S.os, "scandir", slow):
            entries, truncated = S.scan([str(self.home / "Documents")], max_seconds=0.2)
        self.assertLess(time.monotonic() - t0, 5)
        self.assertTrue(truncated)
        self.assertIn(f"{self.home}/Documents/a.txt", entries)
        self.assertEqual(signal.getitimer(signal.ITIMER_REAL), (0.0, 0.0), "the timer is off after")

    def test_only_its_own_files_are_written_or_removed(self):
        victim = self.home / "notes.txt"
        victim.write_text("keep")
        for args in (("scan", victim, self.home), ("clear", victim), ("write-config", victim, '{"version":1}'),
                     ("scan", "relative/start_search_index.json"), ("clear", self.home / "x" / ".." / "start_search_index.json")):
            r = self.run_script(*args)
            self.assertNotEqual(r.returncode, 0, args)
        self.assertEqual(victim.read_text(), "keep")
        self.tree(["Documents/a.txt"])
        self.run_script("scan", self.index, self.home / "Documents")
        self.assertTrue(self.index.exists())
        self.assertEqual(self.run_script("clear", self.index).returncode, 0)
        self.assertFalse(self.index.exists())
        self.assertEqual(self.run_script("clear", self.index).returncode, 0, "clearing twice is fine")

    def test_write_config_checked_private(self):
        config = self.cache / "start_search.json"
        r = self.run_script("write-config", config, json.dumps({"version": 1, "files": False,
                                                                "roots": ["/a/", "rel", "/", "/b"], "extra": "x"}))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(config.read_text()), {"version": 1, "files": False, "roots": ["/a", "/b"]})
        self.assertEqual(stat.S_IMODE(config.stat().st_mode), 0o600)
        r = self.run_script("write-config", config, json.dumps({"version": 1, "roots": None}))
        self.assertEqual(json.loads(config.read_text()), {"version": 1, "files": True, "roots": None})
        for bad in ("nope", "[]", '{"version":2}', '{"version":1,"roots":"x"}'):
            self.assertEqual(self.run_script("write-config", config, bad).returncode, 1, bad)
        self.assertEqual(json.loads(config.read_text())["roots"], None, "a refused write leaves the file")

    def test_stopped_scan_leaves_the_old_index(self):
        self.tree(["Documents/a.txt"])
        self.run_script("scan", self.index, self.home / "Documents")
        before = self.index.read_text()
        p = subprocess.Popen([sys.executable, "-I", "-c",
                              "import sys, time, importlib.util as u\n"
                              f"s = u.spec_from_file_location('s', {str(SCRIPT)!r}); m = u.module_from_spec(s); s.loader.exec_module(m)\n"
                              "m.scan = lambda *a, **k: (time.sleep(30), ([], False))[1]\n"
                              "sys.exit(m.main(sys.argv))",
                              "scan", str(self.index), str(self.home / "Documents")], env=self.env)
        time.sleep(0.5)
        p.send_signal(signal.SIGTERM)
        self.assertEqual(p.wait(timeout=10), 143)
        self.assertEqual(self.index.read_text(), before)
        self.assertEqual([x.name for x in self.cache.iterdir()], ["start_search_index.json"])

    def test_defaults_are_the_xdg_user_folders(self):
        (self.home / ".config").mkdir()
        self.tree(["Bureau/", "Documents/", "Téléchargements/", "Images/", "Vidéos/", "Autre/"])
        (self.home / ".config" / "user-dirs.dirs").write_text(
            '# xdg-user-dirs\nXDG_DESKTOP_DIR="$HOME/Bureau"\nXDG_DOCUMENTS_DIR="$HOME/Documents"\n'
            'XDG_DOWNLOAD_DIR="$HOME/Téléchargements"\nXDG_PICTURES_DIR="$HOME/Images"\n'
            'XDG_MUSIC_DIR="$HOME/Musique"\nXDG_VIDEOS_DIR="$HOME/Vidéos"\nXDG_TEMPLATES_DIR="$HOME/Autre"\n'
            'XDG_PUBLICSHARE_DIR="$HOME/"\n')
        r = self.run_script("defaults")
        h = str(self.home)
        # Music is set to a folder that does not exist: left out; Templates is not a default.
        self.assertEqual(json.loads(r.stdout), [f"{h}/Bureau", f"{h}/Documents", f"{h}/Téléchargements", f"{h}/Images",
                                                f"{h}/Vidéos"])
        # A folder set to the home itself is turned off.
        (self.home / ".config" / "user-dirs.dirs").write_text('XDG_DESKTOP_DIR="$HOME/"\nXDG_DOCUMENTS_DIR="$HOME/Documents"\n')
        self.assertEqual(json.loads(self.run_script("defaults").stdout)[0], f"{h}/Documents")

    def test_defaults_without_user_dirs_file(self):
        self.tree(["Documents/", "Downloads/", "Musique/"])
        h = str(self.home)
        self.assertEqual(json.loads(self.run_script("defaults").stdout), [f"{h}/Documents", f"{h}/Downloads", f"{h}/Musique"])

    def test_resolve(self):
        self.tree(["Projets/"])
        self.assertEqual(json.loads(self.run_script("resolve", " ~/Projets ").stdout), f"{self.home}/Projets")
        self.assertEqual(json.loads(self.run_script("resolve", "$HOME/Projets/").stdout), f"{self.home}/Projets")
        for bad in ("~/missing", "/", "Projets", "~/Projets/../Projets", "/etc/passwd"):
            self.assertEqual(self.run_script("resolve", bad).returncode, 1, bad)


if __name__ == "__main__":
    unittest.main()
