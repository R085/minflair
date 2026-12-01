#!/usr/bin/env python3
"""The start menu's file index (Core/Services/FileSearchService.qml; tests/test_start_search.py).

Like Windows, not everything is indexed: only the folders the user chose (Settings > Search), the
XDG user folders by default. The shell runs this script when the menu searches and the index is
old or was made for other folders, or when the user asks from Settings; never at rest, never as a
watcher. Every path is an argument (an argument array, never a shell line).

    start_search.py defaults
        The XDG user folders that exist (Desktop, Documents, Download, Pictures, Music, Videos),
        as a JSON list on stdout.
    start_search.py resolve PATH
        PATH as a folder to index ("~" expanded), absolute: a JSON string on stdout; exit 1 when it
        is not an existing folder or is "/".
    start_search.py scan INDEX ROOT...
        Lists the folders and files under the roots into INDEX (start_search_index.json):
        breadth first (the shallow ones kept when a bound is reached), at most MAX_DEPTH folders
        down, MAX_ENTRIES entries, MAX_BYTES of paths (the reader takes 8 MB at most), MAX_SECONDS
        (checked at each entry, and a timer one second later cuts a folder that is slow to list);
        hidden files and folders skipped, and names a display could misread (bidirectional
        overrides, invisible controls, line separators); symbolic links
        listed but never followed (no loop, nothing outside the roots); a folder reached twice
        (overlapping roots) read once. Written atomically (a private temporary file renamed over
        it), mode 0600, in a 0700 folder; a scan stopped (SIGTERM) leaves the old index intact.
        Prints {"count", "truncated"}.
    start_search.py write-config CONFIG JSON
        Writes the settings (start_search.json) the same way, checked.
    start_search.py clear INDEX
        Removes the index.

Time limit: a folder on a slow network mount (sshfs, NFS, rclone) inside a chosen folder is cut by
the timer; but a hard NFS mount that does not answer can hold a read where no signal lands (the
kernel's uninterruptible wait): the scan then ends only when the mount answers, the shell's stop
included. Choose such folders knowingly.

The INDEX and CONFIG file names are fixed (start_search_index.json, start_search.json): nothing
else is written or removed.
"""

import json
import os
import signal
import stat
import sys
import tempfile
import time
from collections import deque

INDEX_NAME = "start_search_index.json"
CONFIG_NAME = "start_search.json"
INDEX_VERSION = 1
CONFIG_VERSION = 1
MAX_ENTRIES = 20000
MAX_DEPTH = 8
MAX_SECONDS = 3.0
# Below start_search.js's MAX_INDEX_TEXT (8 MB): UTF-8 bytes are never fewer than its UTF-16 units.
MAX_BYTES = 7 * 1024 * 1024
MAX_ROOTS = 32
MAX_PATH = 4096
MAX_CONFIG_TEXT = 256 * 1024
# Generated trees, never what one looks for, and big enough to crowd out the rest.
SKIP_DIRS = frozenset({"node_modules", "__pycache__"})
XDG_KEYS = ("DESKTOP", "DOCUMENTS", "DOWNLOAD", "PICTURES", "MUSIC", "VIDEOS")
# Without user-dirs.dirs: the usual names, English and French.
FALLBACK = (("Desktop", "Bureau"), ("Documents",), ("Downloads", "Téléchargements"), ("Pictures", "Images"),
            ("Music", "Musique"), ("Videos", "Vidéos"))


def _clean(path):
    """An absolute, normalized path without control characters, not "/"; None otherwise."""
    if not isinstance(path, str) or not path or len(path) > MAX_PATH or not path.startswith("/"):
        return None
    if any(_bad_char(c) for c in path):
        return None
    parts = [p for p in path.split("/") if p]
    if not parts or any(p in (".", "..") for p in parts):
        return None
    return "/" + "/".join(parts)


def _home():
    home = os.environ.get("HOME", "")
    return _clean(home)


def default_roots():
    home = _home()
    if home is None:
        return []
    config_home = os.environ.get("XDG_CONFIG_HOME") or os.path.join(home, ".config")
    found = {}
    try:
        with open(os.path.join(config_home, "user-dirs.dirs"), encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line.startswith("XDG_") or "=" not in line:
                    continue
                key, value = line.split("=", 1)
                key = key[4:].removesuffix("_DIR")
                value = value.strip().strip('"')
                if value.startswith("$HOME"):
                    value = home + value[5:]
                found[key] = _clean(value)
    except OSError:
        pass
    out = []
    for key, names in zip(XDG_KEYS, FALLBACK):
        candidates = [found[key]] if key in found else [os.path.join(home, n) for n in names]
        for c in candidates:
            c = _clean(c)
            # A user folder set to the home itself is a folder turned off (xdg-user-dirs).
            if c and c != home and c not in out and os.path.isdir(c):
                out.append(c)
                break
    return out


def resolve(text):
    home = _home()
    t = text.strip()
    if home is not None:
        if t in ("~", "$HOME"):
            t = home
        elif t.startswith("~/"):
            t = home + t[1:]
        elif t.startswith("$HOME/"):
            t = home + t[5:]
    path = _clean(t)
    if path is None or not os.path.isdir(path):
        return None
    return path


def _private_dir(path):
    os.makedirs(path, mode=0o700, exist_ok=True)


def _atomic_write(path, text):
    """`text` into `path` through a 0600 temporary file in the same folder, renamed over it."""
    folder = os.path.dirname(path)
    _private_dir(folder)
    fd, tmp = tempfile.mkstemp(prefix="." + os.path.basename(path) + ".", suffix=".tmp", dir=folder)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, path)
        tmp = None
    finally:
        if tmp is not None:
            try:
                os.unlink(tmp)
            except OSError:
                pass


def _bad_char(c):
    """A character a name may not hold: C0 and C1 controls, line and paragraph separators,
    bidirectional marks and overrides ("facture\u202efdp.exe" shown as "factureexe.pdf"),
    invisible operators and the byte order mark."""
    o = ord(c)
    return (o < 32 or 0x7F <= o <= 0x9F or o in (0x061C, 0x200E, 0x200F, 0x2028, 0x2029, 0xFEFF)
            or 0x202A <= o <= 0x202E or 0x2060 <= o <= 0x2069 or o == 0x200B)


def _name_ok(name):
    if name.startswith("."):
        return False
    try:
        name.encode("utf-8")
    except UnicodeEncodeError:  # not UTF-8 on disk: no path the shell could hand back
        return False
    return not any(_bad_char(c) for c in name)


class _OutOfTime(Exception):
    pass


def _out_of_time(signum, frame):
    raise _OutOfTime()


def scan(roots, max_entries=MAX_ENTRIES, max_depth=MAX_DEPTH, max_seconds=MAX_SECONDS, max_bytes=MAX_BYTES):
    """(entries, truncated): absolute paths, folders ending in "/"."""
    entries = []
    # A timer one second past the bound: a folder slow to list (a network mount) is cut there.
    old = signal.signal(signal.SIGALRM, _out_of_time)
    signal.setitimer(signal.ITIMER_REAL, max_seconds + 1)
    try:
        return _walk(roots, entries, max_entries, max_depth, time.monotonic() + max_seconds, max_bytes)
    except _OutOfTime:
        return entries, True
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0)
        signal.signal(signal.SIGALRM, old)


def _walk(roots, entries, max_entries, max_depth, deadline, max_bytes):
    seen = set()
    queue = deque((r, 0) for r in roots)
    truncated = False
    size = 0
    while queue:
        if time.monotonic() > deadline:
            truncated = True
            break
        folder, depth = queue.popleft()
        try:
            st = os.stat(folder, follow_symlinks=depth == 0)
        except OSError:
            continue
        if not stat.S_ISDIR(st.st_mode) or (st.st_dev, st.st_ino) in seen:
            continue
        seen.add((st.st_dev, st.st_ino))
        try:
            with os.scandir(folder) as it:
                children = sorted(it, key=lambda e: e.name)
        except OSError:
            continue
        for e in children:
            if time.monotonic() > deadline:
                return entries, True
            if not _name_ok(e.name):
                continue
            path = folder + "/" + e.name
            if len(path) >= MAX_PATH:
                continue
            try:
                is_dir = e.is_dir(follow_symlinks=False)
                is_file = e.is_file(follow_symlinks=False) or e.is_symlink()
            except OSError:
                continue
            if is_dir:
                if e.name in SKIP_DIRS:
                    continue
                path += "/"
            elif not is_file:
                continue  # sockets, pipes, devices
            # Its bytes in the JSON list: the UTF-8 path, its quotes and comma, and one more for each
            # " or \\ (escaped; no other character a name may hold is).
            cost = len(path.encode("utf-8")) + path.count('"') + path.count("\\") + 3
            if size + cost > max_bytes:
                return entries, True
            size += cost
            entries.append(path)
            if is_dir and depth + 1 < max_depth:
                queue.append((path[:-1], depth + 1))
            if len(entries) >= max_entries:
                return entries, True
    return entries, truncated or bool(queue)


def _check_target(path, name):
    clean = _clean(path)
    if clean is None or os.path.basename(clean) != name:
        sys.exit(f"start_search: refused path {path!r} (must be an absolute …/{name})")
    return clean


def _on_term(signum, frame):
    raise SystemExit(143)


def main(argv):
    if len(argv) < 2:
        sys.exit(__doc__)
    cmd = argv[1]
    if cmd == "defaults":
        print(json.dumps(default_roots()))
        return 0
    if cmd == "resolve" and len(argv) == 3:
        path = resolve(argv[2])
        if path is None:
            return 1
        print(json.dumps(path))
        return 0
    if cmd == "scan" and len(argv) >= 3:
        signal.signal(signal.SIGTERM, _on_term)
        index = _check_target(argv[2], INDEX_NAME)
        roots = []
        for r in argv[3:]:
            c = _clean(r)
            if c is not None and c not in roots and len(roots) < MAX_ROOTS:
                roots.append(c)
        try:
            os.nice(10)
        except OSError:
            pass
        os.umask(0o077)
        max_entries = int(os.environ.get("START_SEARCH_MAX_ENTRIES", MAX_ENTRIES))
        max_depth = int(os.environ.get("START_SEARCH_MAX_DEPTH", MAX_DEPTH))
        max_seconds = float(os.environ.get("START_SEARCH_MAX_SECONDS", MAX_SECONDS))
        max_bytes = int(os.environ.get("START_SEARCH_MAX_BYTES", MAX_BYTES))
        entries, truncated = scan(roots, min(max_entries, MAX_ENTRIES), min(max_depth, MAX_DEPTH),
                                  min(max_seconds, MAX_SECONDS), min(max_bytes, MAX_BYTES))
        doc = {"version": INDEX_VERSION, "created": int(time.time() * 1000), "roots": roots,
               "truncated": truncated, "entries": entries}
        _atomic_write(index, json.dumps(doc, ensure_ascii=False, separators=(",", ":")))
        print(json.dumps({"count": len(entries), "truncated": truncated}))
        return 0
    if cmd == "write-config" and len(argv) == 4:
        config = _check_target(argv[2], CONFIG_NAME)
        if len(argv[3]) > MAX_CONFIG_TEXT:
            return 1
        try:
            o = json.loads(argv[3])
        except ValueError:
            return 1
        if not isinstance(o, dict) or o.get("version") != CONFIG_VERSION:
            return 1
        roots = o.get("roots")
        if roots is not None:
            if not isinstance(roots, list):
                return 1
            roots = [c for c in (_clean(r) for r in roots[:MAX_ROOTS]) if c is not None]
        os.umask(0o077)
        _atomic_write(config, json.dumps({"version": CONFIG_VERSION, "files": o.get("files") is not False,
                                          "roots": roots}, ensure_ascii=False))
        return 0
    if cmd == "clear" and len(argv) == 3:
        index = _check_target(argv[2], INDEX_NAME)
        try:
            os.unlink(index)
        except FileNotFoundError:
            pass
        return 0
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
