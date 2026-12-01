"""Guards against binding cycles between Minflair's Core singletons.

A singleton whose property default binds to another singleton that reads it back is created
half-initialised: in the live shell Constants came out undefined (Constants.frameRadius read
HyprlandService.hyprRounding, whose default was Constants.size3Xl) and the bar broke, while the
offscreen QML tests, which stand stubs in for the singletons, passed. These checks read the real
files:
- every HyprlandService property Constants reads has a literal default;
- HyprlandService does not name Constants at all (any form: a one-line or multi-line binding, a
  child object's or a Binding's property, a function);
- no chain of bindings between the Core singletons leads from Constants back to it, through any
  number of singletons. A binding is what a singleton declares outside its functions and signal
  handlers (those run later, once every singleton exists): property defaults, one-line or
  multi-line, and child objects' properties.
"""

import re
import unittest
from collections import deque
from pathlib import Path

CORE = Path(__file__).resolve().parents[1] / "config" / "quickshell" / "Core"
CONSTANTS = CORE / "Constants.qml"
HYPRLAND = CORE / "Services" / "HyprlandService.qml"

LITERAL = re.compile(r"^(-?\d+(\.\d+)?|true|false|\"[^\"]*\"|'[^']*')$")


def _code(text):
    """The file without its // comments (string contents never hold "//" here)."""
    return "\n".join(line.split("//", 1)[0] for line in text.splitlines())


def _bindings(text):
    """The file's declarations, without function bodies and signal handlers."""
    out = []
    lines = _code(text).splitlines()
    i = 0
    while i < len(lines):
        line = lines[i]
        is_property = re.match(r"\s*(readonly\s+)?property\b", line)
        if re.match(r"\s*(function\b|on[A-Z]\w*\s*:)", line) or (
            not is_property and (re.search(r"\bfunction\s*\(", line) or re.search(r"=>\s*\{", line))
        ):
            depth = line.count("{") - line.count("}")
            i += 1
            while depth > 0 and i < len(lines):
                depth += lines[i].count("{") - lines[i].count("}")
                i += 1
            continue
        out.append(line)
        i += 1
    return "\n".join(out)


def _singletons():
    files = list(CORE.glob("*.qml")) + list((CORE / "Services").glob("*.qml"))
    return {p.stem: p for p in files if "pragma Singleton" in p.read_text()}


def _graph():
    files = _singletons()
    return {
        name: {m for m in re.findall(r"\b([A-Z]\w+)\.", _bindings(path.read_text())) if m in files and m != name}
        for name, path in files.items()
    }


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

    def test_hyprland_service_never_names_constants(self):
        self.assertNotRegex(_code(HYPRLAND.read_text()), r"\bConstants\.")

    def test_no_binding_chain_back_to_constants(self):
        graph = _graph()
        self.assertIn("HyprlandService", graph["Constants"], "the graph sees Constants' bindings")
        seen = set()
        queue = deque([[n] for n in sorted(graph["Constants"])])
        while queue:
            path = queue.popleft()
            for nxt in sorted(graph.get(path[-1], ())):
                self.assertNotEqual(nxt, "Constants", "a cycle: Constants -> " + " -> ".join(path) + " -> Constants")
                if nxt not in seen:
                    seen.add(nxt)
                    queue.append(path + [nxt])

    def test_the_graph_sees_multi_line_and_child_bindings(self):
        text = """
        property int a: {
            return Constants.size2Xl;
        }
        Binding { target: x; property: "y"; value: Constants.sizeLg }
        function f() { return Constants.sizeXs; }
        onFooChanged: {
            Constants.sizeMd;
        }
        """
        kept = _bindings(text)
        self.assertEqual(kept.count("Constants."), 2, kept)


if __name__ == "__main__":
    unittest.main()
