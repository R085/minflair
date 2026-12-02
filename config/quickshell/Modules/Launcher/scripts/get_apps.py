#!/usr/bin/env python3
import sys

sys.dont_write_bytecode = True

import configparser
import json
import os
import unicodedata
from pathlib import Path


def message_locale(env=None):
    """The locale texts are shown in: the first set of LC_ALL, LC_MESSAGES, LANG (POSIX's order for
    messages, the one Minflair's lang.js follows), or "" for C / POSIX / none."""
    env = os.environ if env is None else env
    for var in ("LC_ALL", "LC_MESSAGES", "LANG"):
        value = env.get(var, "")
        if value:
            return "" if value in ("C", "POSIX") or value.startswith("C.") else value
    return ""


def locale_keys(locale):
    """The localized keys to try, best first (Desktop Entry spec, "Localized values for keys"):
    lang_COUNTRY@MODIFIER, lang_COUNTRY, lang@MODIFIER, lang; the encoding is dropped."""
    if not locale:
        return []
    rest, _, modifier = locale.partition("@")
    rest = rest.split(".", 1)[0]
    lang, _, country = rest.partition("_")
    keys = []
    if country and modifier:
        keys.append(f"{lang}_{country}@{modifier}")
    if country:
        keys.append(f"{lang}_{country}")
    if modifier:
        keys.append(f"{lang}@{modifier}")
    keys.append(lang)
    return [k for k in keys if k]


def localized(section, key, keys):
    """The value of `key` in the session's language (Name[fr] for « Fichiers »), else the plain one."""
    for k in keys:
        value = section.get(f"{key}[{k}]", "").strip()
        if value:
            return value
    return section.get(key, "").strip()


KEYWORDS_MAX = 16
KEYWORD_LEN_MAX = 64


def search_terms(section, keys, shown):
    """What else finds the application: its plain Name ("Files" for « Fichiers »: a French session
    still finds it in English), its GenericName and Keywords, localized and plain. Without the
    name shown, no repeats (case ignored), at most KEYWORDS_MAX short terms."""
    raw = [section.get("Name", "")]
    for key in ("GenericName", "Keywords"):
        raw.append(localized(section, key, keys))
        raw.append(section.get(key, ""))
    terms, seen = [], {shown.casefold()}
    for value in raw:
        for term in value.split(";"):
            term = term.strip()
            if term and len(term) <= KEYWORD_LEN_MAX and term.casefold() not in seen:
                seen.add(term.casefold())
                terms.append(term)
    return terms[:KEYWORDS_MAX]


def sort_key(name):
    """Alphabetical as a reader expects it: « Éditeur » with the E's, not after Z."""
    decomposed = unicodedata.normalize("NFKD", name)
    return "".join(c for c in decomposed if not unicodedata.combining(c)).casefold()


def get_apps():
    apps = []
    seen_execs = set()
    keys = locale_keys(message_locale())

    # Search standard XDG application directories
    xdg_dirs = os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    paths = [Path(p) / "applications" for p in xdg_dirs]
    paths.append(Path.home() / ".local" / "share" / "applications")
    paths.append(
        Path.home()
        / ".local"
        / "share"
        / "flatpak"
        / "exports"
        / "share"
        / "applications"
    )
    paths.append(Path("/var/lib/flatpak/exports/share/applications"))

    for d in paths:
        if not d.is_dir():
            continue
        for f in d.glob("*.desktop"):
            try:
                config = configparser.ConfigParser(interpolation=None)
                config.read(f, encoding="utf-8")
                if "Desktop Entry" in config:
                    entry = config["Desktop Entry"]

                    if (
                        entry.get("NoDisplay", "false").lower() == "true"
                        or entry.get("Hidden", "false").lower() == "true"
                    ):
                        continue

                    name = localized(entry, "Name", keys)
                    raw_exec = entry.get("Exec", "").strip()
                    executable = raw_exec.split(" %")[0].replace('"', "").strip()

                    if executable.startswith("/usr/bin/"):
                        executable = executable[9:]

                    icon = entry.get("Icon", "").replace('"', "").strip()
                    terminal = entry.get("Terminal", "false").lower() == "true"

                    actions = []
                    if "Actions" in entry:
                        action_keys = entry.get("Actions", "").strip(";").split(";")
                        for ak in action_keys:
                            ak = ak.strip()
                            if not ak:
                                continue
                            action_group = f"Desktop Action {ak}"
                            if action_group in config:
                                a_entry = config[action_group]
                                a_name = localized(a_entry, "Name", keys)
                                a_exec = a_entry.get("Exec", "").strip()
                                if a_name and a_exec:
                                    actions.append(
                                        {
                                            "name": a_name,
                                            "exec": a_exec.split(" %")[0]
                                            .replace('"', "")
                                            .strip(),
                                        }
                                    )

                    if name and executable and executable not in seen_execs:
                        apps.append(
                            {
                                "name": name,
                                "exec": raw_exec.split(" %")[0].strip(),
                                "icon": icon,
                                "terminal": terminal,
                                "actions": actions,
                                "keywords": search_terms(entry, keys, name),
                            }
                        )
                        seen_execs.add(executable)
            except Exception:
                continue

    return sorted(apps, key=lambda x: sort_key(x["name"]))


if __name__ == "__main__":
    print(json.dumps(get_apps()))
