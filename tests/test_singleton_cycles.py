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
  multi-line, and child objects' properties;
- no cycle at all between any two of the shell's singletons (Core, Core/Services, Core/Utils and
  Modules), counting Component.onCompleted, which runs during the creation (retours-6 incident:
  checked, it was not a cycle, but a cycle would break the same way).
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


def _on_completed(text):
    """The bodies of Component.onCompleted: they run while the singleton is being created."""
    out = []
    lines = _code(text).splitlines()
    i = 0
    while i < len(lines):
        if re.match(r"\s*Component\.onCompleted\s*:", lines[i]):
            depth = lines[i].count("{") - lines[i].count("}")
            out.append(lines[i])
            i += 1
            while depth > 0 and i < len(lines):
                depth += lines[i].count("{") - lines[i].count("}")
                out.append(lines[i])
                i += 1
            continue
        i += 1
    return "\n".join(out)


def _singletons():
    # Every singleton of the shell (Core, Core/Services, Core/Utils, and the few under Modules).
    files = CORE.parent.rglob("*.qml")
    return {p.stem: p for p in files if "pragma Singleton" in p.read_text()}


def _graph():
    files = _singletons()
    return {
        name: {m for m in re.findall(r"\b([A-Z]\w+)\.", _bindings(path.read_text()) + "\n" + _on_completed(path.read_text()))
               if m in files and m != name}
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

    def test_no_cycle_between_any_two_singletons(self):
        # Any cycle, not only through Constants: whichever singleton a reload or a new entry point
        # creates first, a cycle leaves one of them half-made. Component.onCompleted counts (it runs
        # during the creation).
        graph = _graph()
        self.assertIn("ToileService", graph)
        self.assertIn("BarStyleConfig", graph, "the singletons outside Core are seen too")

        def walk(start, node, path):
            for nxt in sorted(graph.get(node, ())):
                self.assertNotEqual(nxt, start, "a cycle: " + " -> ".join(path + [nxt]))
                if nxt not in path and len(path) < 8:
                    walk(start, nxt, path + [nxt])

        for start in sorted(graph):
            walk(start, start, [start])

    def test_on_completed_counts_as_creation(self):
        text = """
        Component.onCompleted: {
            AppState.activeWidget;
        }
        onFooChanged: AppState.x
        """
        self.assertEqual(_on_completed(text).count("AppState."), 1)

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
