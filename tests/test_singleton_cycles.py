"""Guards against binding cycles between Minflair's Core singletons.

A singleton whose property default binds to another singleton that reads it back is created
half-initialised: in the live shell Constants came out undefined (Constants.frameRadius read
HyprlandService.hyprRounding, whose default was Constants.size3Xl) and the bar broke, while the
offscreen QML tests, which stand stubs in for the singletons, passed. These checks read the real
files: every HyprlandService property Constants reads has a literal default, and HyprlandService
binds no property to Constants.
"""

import re
import unittest
from pathlib import Path

CORE = Path(__file__).resolve().parents[1] / "config" / "quickshell" / "Core"
CONSTANTS = CORE / "Constants.qml"
HYPRLAND = CORE / "Services" / "HyprlandService.qml"

LITERAL = re.compile(r"^(-?\d+(\.\d+)?|true|false|\"[^\"]*\"|'[^']*')$")


def _code(text):
    """The file without its // comments (string contents never hold "//" here)."""
    return "\n".join(line.split("//", 1)[0] for line in text.splitlines())


class SingletonCycleTests(unittest.TestCase):
    def test_constants_reads_only_literal_hyprland_defaults(self):
        constants = _code(CONSTANTS.read_text())
        hypr = _code(HYPRLAND.read_text())
        read = sorted(set(re.findall(r"HyprlandService\.(\w+)", constants)))
        self.assertIn("hyprRounding", read)
        self.assertIn("hyprRoundingPower", read)
        for name in read:
            m = re.search(r"^\s*(?:readonly\s+)?property\s+\w+\s+" + name + r"\s*:\s*(.+?)\s*$", hypr, re.M)
            self.assertIsNotNone(m, f"HyprlandService.{name} is declared")
            self.assertRegex(m.group(1), LITERAL, f"HyprlandService.{name} has a literal default")

    def test_hyprland_service_binds_nothing_to_constants(self):
        hypr = _code(HYPRLAND.read_text())
        for m in re.finditer(r"^\s*(?:readonly\s+)?property\s+\w+\s+(\w+)\s*:\s*(.+)$", hypr, re.M):
            self.assertNotIn("Constants.", m.group(2), f"HyprlandService.{m.group(1)} binds to Constants")


if __name__ == "__main__":
    unittest.main()
