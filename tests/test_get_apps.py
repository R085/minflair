"""The applications' names in the session's language (config/quickshell/Modules/Launcher/scripts/
get_apps.py): the message locale (LC_ALL, LC_MESSAGES, LANG), the localized keys tried, best first,
and a .desktop file read with Name[fr] (« Fichiers »), its actions too. Everything in a temporary
folder (XDG_DATA_DIRS and HOME set there)."""

import configparser
import importlib.util
import os
import tempfile
import unittest
import unittest.mock
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "config" / "quickshell" / "Modules" / "Launcher" / "scripts" / "get_apps.py"
_spec = importlib.util.spec_from_file_location("get_apps", SCRIPT)
G = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(G)

DESKTOP = """[Desktop Entry]
Name=Files
Name[fr]=Fichiers
Name[de_DE]=Dateien
GenericName=File Manager
GenericName[fr]=Gestionnaire de fichiers
Keywords=folder;manager;explore;
Keywords[fr]=dossier;gestionnaire;
Exec=nautilus --new-window %U
Icon=org.gnome.Nautilus
Actions=new-window;

[Desktop Action new-window]
Name=New Window
Name[fr]=Nouvelle fenêtre
Exec=nautilus --new-window
"""


class GetAppsLocaleTests(unittest.TestCase):
    def test_message_locale_follows_posix_order(self):
        self.assertEqual(G.message_locale({"LANG": "fr_FR.UTF-8"}), "fr_FR.UTF-8")
        self.assertEqual(G.message_locale({"LC_MESSAGES": "en_GB.UTF-8", "LANG": "fr_FR.UTF-8"}), "en_GB.UTF-8")
        self.assertEqual(G.message_locale({"LC_ALL": "de_DE", "LC_MESSAGES": "fr_FR"}), "de_DE")
        self.assertEqual(G.message_locale({"LC_ALL": "", "LANG": "fr_FR"}), "fr_FR", "empty is unset")
        self.assertEqual(G.message_locale({"LANG": "C.UTF-8"}), "")
        self.assertEqual(G.message_locale({"LANG": "POSIX"}), "")
        self.assertEqual(G.message_locale({}), "")

    def test_locale_keys_best_first(self):
        self.assertEqual(G.locale_keys("fr_FR.UTF-8"), ["fr_FR", "fr"])
        self.assertEqual(G.locale_keys("sr_RS@latin"), ["sr_RS@latin", "sr_RS", "sr@latin", "sr"])
        self.assertEqual(G.locale_keys("fr"), ["fr"])
        self.assertEqual(G.locale_keys(""), [])

    def test_localized_falls_back_to_the_plain_name(self):
        cp = configparser.ConfigParser(interpolation=None)
        cp.read_string(DESKTOP)
        entry = cp["Desktop Entry"]
        self.assertEqual(G.localized(entry, "Name", ["fr_FR", "fr"]), "Fichiers")
        self.assertEqual(G.localized(entry, "Name", ["de_DE", "de"]), "Dateien")
        self.assertEqual(G.localized(entry, "Name", ["it_IT", "it"]), "Files")
        self.assertEqual(G.localized(entry, "Name", []), "Files")

    def test_get_apps_reads_the_localized_names(self):
        with tempfile.TemporaryDirectory() as tmp:
            share = Path(tmp) / "share"
            (share / "applications").mkdir(parents=True)
            (share / "applications" / "org.gnome.Nautilus.desktop").write_text(DESKTOP, encoding="utf-8")
            env = {"XDG_DATA_DIRS": str(share), "HOME": str(Path(tmp) / "home"), "LANG": "fr_FR.UTF-8"}
            with unittest.mock.patch.dict(os.environ, env, clear=True):
                apps = G.get_apps()
            self.assertEqual(len(apps), 1)
            self.assertEqual(apps[0]["name"], "Fichiers")
            self.assertEqual(apps[0]["exec"], "nautilus --new-window")
            self.assertEqual(apps[0]["actions"][0]["name"], "Nouvelle fenêtre")
            self.assertEqual(apps[0]["keywords"], ["Files", "Gestionnaire de fichiers", "File Manager", "dossier",
                                                   "gestionnaire", "folder", "manager", "explore"],
                             "the English name and the generic name and keywords, both languages")
            env["LANG"] = "en_US.UTF-8"
            with unittest.mock.patch.dict(os.environ, env, clear=True):
                english = G.get_apps()[0]
            self.assertEqual(english["name"], "Files")
            self.assertNotIn("Files", english["keywords"], "not the name shown again")
            self.assertIn("File Manager", english["keywords"])

    def test_search_terms_are_bounded(self):
        cp = configparser.ConfigParser(interpolation=None)
        cp.read_string("[Desktop Entry]\nName=A\nKeywords=" + ";".join(f"k{i}" for i in range(40)) + ";" + "x" * 200 + "\n")
        terms = G.search_terms(cp["Desktop Entry"], [], "A")
        self.assertEqual(len(terms), G.KEYWORDS_MAX)
        self.assertTrue(all(len(t) <= G.KEYWORD_LEN_MAX for t in terms))

    def test_accented_names_sort_with_their_letter(self):
        names = ["Zathura", "Éditeur de texte", "Fichiers", "eog"]
        self.assertEqual(sorted(names, key=G.sort_key), ["Éditeur de texte", "eog", "Fichiers", "Zathura"])


if __name__ == "__main__":
    unittest.main()
