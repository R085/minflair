"""The beta HUD never writes the user's Hyprland configuration (~/.config/hypr).

Quickshell run from a worktree (the beta) gives MINFLAIR_HYPR_READONLY=1 to every process that may
write there (HyprlandService.hyprConfigEnv): the scripts then write nothing under hypr/, and
without the variable they behave as before.
"""
import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parents[1]
QS = REPO_ROOT / "config" / "quickshell"
SCRIPTS_DIR = QS / "Scripts"
THEME_DIR = SCRIPTS_DIR / "theme"
SYSTEM_DIR = SCRIPTS_DIR / "system"

sys.path.insert(0, str(SCRIPTS_DIR))
sys.path.insert(0, str(THEME_DIR))
sys.path.insert(0, str(SYSTEM_DIR))

import apply_cursor  # noqa: E402
import hypr_monitors  # noqa: E402
from theme_appliers import hyprland  # noqa: E402


def load_update_hypr_prefs():
    path = QS / "Core" / "Services" / "scripts" / "update_hypr_prefs.py"
    spec = importlib.util.spec_from_file_location("update_hypr_prefs", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


update_hypr_prefs = load_update_hypr_prefs()

USERPREFS = "hl.config({\n\tdecoration = {\n\t\trounding = 32,\n\t},\n})\n"
ENVS = 'hl.env("XCURSOR_THEME", "Old")\nhl.env("XCURSOR_SIZE", "24")\n'
COLORS = {
    "bg": "#101010",
    "fg": "#eeeeee",
    "bgSecondary": "#181818",
    "bgTertiary": "#202020",
    "bgAccent": "#2a2a2a",
    "bgAccentComplementary": "#302030",
    "overlayBase": "#202020",
    "accent": "#b7c5e0",
    "accentComplementary": "#f57eb6",
    "muted": "#888888",
    "border": "#333333",
    "shadow": "#000000",
    "is_dark": True,
}


class HyprReadonlyTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home = Path(self.tmp.name)
        self.hypr = self.home / ".config" / "hypr"
        self.hypr.mkdir(parents=True)
        env = mock.patch.dict(
            os.environ,
            {"HOME": str(self.home), "XDG_CONFIG_HOME": str(self.home / ".config")},
        )
        env.start()
        self.addCleanup(env.stop)
        os.environ.pop("MINFLAIR_HYPR_READONLY", None)

    def readonly(self):
        os.environ["MINFLAIR_HYPR_READONLY"] = "1"

    def test_userprefs_untouched_in_the_beta(self):
        prefs = self.hypr / "userprefs.lua"
        prefs.write_text(USERPREFS, encoding="utf-8")
        self.readonly()
        with mock.patch.object(sys, "argv", ["x", '{"decoration": {"rounding": 10}}']):
            update_hypr_prefs.main()
        self.assertEqual(prefs.read_text(encoding="utf-8"), USERPREFS)

    def test_userprefs_written_outside_the_beta(self):
        prefs = self.hypr / "userprefs.lua"
        prefs.write_text(USERPREFS, encoding="utf-8")
        with mock.patch.object(sys, "argv", ["x", '{"decoration": {"rounding": 10}}']):
            update_hypr_prefs.main()
        self.assertIn("rounding = 10", prefs.read_text(encoding="utf-8"))

    def test_monitors_applied_live_not_saved_in_the_beta(self):
        self.readonly()
        monitor = {"name": "eDP-1", "width": 1920, "height": 1080, "refreshRate": 60.0,
                   "scale": 1, "disabled": False}
        with mock.patch.object(hypr_monitors, "monitors", return_value=[monitor]), \
                mock.patch.object(hypr_monitors, "apply_entry") as apply:
            self.assertEqual(hypr_monitors.set_scale("1.25"), 0)
            self.assertEqual(hypr_monitors.set_mode("eDP-1", "1920x1080@60Hz"), 0)
        self.assertTrue(apply.called, "the change still applies live")
        self.assertEqual(list(self.hypr.iterdir()), [], "nothing written under hypr/")

    def test_theme_colors_untouched_in_the_beta(self):
        self.readonly()
        with mock.patch.object(hyprland.subprocess, "run") as run:
            hyprland.apply(str(self.home), COLORS)
        self.assertEqual(list(self.hypr.iterdir()), [])
        run.assert_not_called()

    def test_theme_colors_written_outside_the_beta(self):
        with mock.patch.object(hyprland.subprocess, "run"):
            hyprland.apply(str(self.home), COLORS)
        self.assertTrue((self.hypr / "colors.lua").is_file())

    def test_cursor_envs_untouched_in_the_beta(self):
        envs = self.hypr / "envs.lua"
        envs.write_text(ENVS, encoding="utf-8")
        self.readonly()
        with mock.patch.object(apply_cursor.subprocess, "run"):
            apply_cursor.apply_cursor("New", "32", home=self.home, is_enabled=lambda _: True)
        self.assertEqual(envs.read_text(encoding="utf-8"), ENVS)

    def test_cursor_envs_written_outside_the_beta(self):
        envs = self.hypr / "envs.lua"
        envs.write_text(ENVS, encoding="utf-8")
        with mock.patch.object(apply_cursor.subprocess, "run"):
            apply_cursor.apply_cursor("New", "32", home=self.home, is_enabled=lambda _: True)
        self.assertIn('"New"', envs.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
