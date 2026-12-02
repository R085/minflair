"""Guards for the split HUD's layers (Core/Utils/HudLayer.js; perf audit n° 3).

- Every layer name of the HUD that toile's session orders is in HudLayer.js ORDER (the order check
  at load reads it), and every other `minflair-*` name is one of the few known to sit on top
  (order 0): a new layer cannot be added without its order.
"""

import re
import unittest
from pathlib import Path

CONFIG = Path(__file__).resolve().parents[1] / "config" / "quickshell"
HUD_JS = CONFIG / "Core" / "Utils" / "HudLayer.js"
# Minflair's own names on top of the split HUD (no order rule: 0, as `quickshell`).
ON_TOP = {"minflair-switcher", "minflair-overview-places", "minflair-overview-labels"}


def _code(text):
    return "\n".join(line.split("//", 1)[0] for line in text.splitlines())


def order_names():
    text = HUD_JS.read_text(encoding="utf-8")
    block = re.search(r"var ORDER = \{(.*?)\};", text, re.S).group(1)
    return dict((n, int(v)) for n, v in re.findall(r'"([a-z-]+)":\s*(\d+)', block))


def qml_names():
    """Every string literal given as a layer's name: WlrLayershell.namespace or HudLayer's layerName
    (both branches of a conditional)."""
    out = {}
    for path in sorted(CONFIG.rglob("*.qml")):
        for i, line in enumerate(_code(path.read_text(encoding="utf-8")).splitlines(), 1):
            m = re.match(r"\s*(WlrLayershell\.namespace|layerName)\s*:\s*(.+)$", line)
            if m:
                for name in re.findall(r'"([^"]+)"', m.group(2)):
                    out.setdefault(name, f"{path.relative_to(CONFIG)}:{i}")
    return out


class HudLayerTests(unittest.TestCase):
    def test_order_is_the_sessions(self):
        order = order_names()
        self.assertEqual(order["quickshell"], 0)
        self.assertEqual(order["minflair-outside"], 40, "the catcher under everything")
        for name, value in order.items():
            if name.startswith("minflair-panel-") or name == "minflair-minimap":
                self.assertEqual(value, 30, name)
            elif name.startswith("minflair-frame-"):
                self.assertEqual(value, 20, name)

    def test_every_layer_name_has_its_order(self):
        order = order_names()
        names = qml_names()
        self.assertIn("minflair-switcher", names, "the scan sees the QML's names")
        for name, where in names.items():
            if name.startswith("minflair-"):
                self.assertTrue(name in order or name in ON_TOP, f"{where}: {name} has no order (HudLayer.js ORDER)")
        for name in ON_TOP:
            self.assertNotIn(name, order)


if __name__ == "__main__":
    unittest.main()
