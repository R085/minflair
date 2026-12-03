"""Guards for the split HUD's layers (Core/Components/HudLayer.qml, Core/Utils/HudLayer.js,
Core/Services/HudFocus.qml; perf audit n° 3).

- One set of names and orders everywhere: the rules of config/hypr/windowrules.lua (HUD_LAYERS, the
  source), HudLayer.js ORDER (the order check at load), and the copy toile's session declares for an
  installed Minflair that predates the rules (lua/toile/session.lua HUD_LAYERS, read from the toile
  tree in $TOILE, default ~/Projets/toile-beta; skipped without it, or before its HUD_LAYERS). Every `minflair-*` layer name of
  the QML has its order, or is one of the few known to sit on top (order 0).
- A HudLayer is never hidden: HudLayer.qml binds `visible: true` and no use of it sets `visible`
  (a hidden layer is destroyed, and Quickshell can crash tearing a window down; shell.qml).
- HudFocus reads no other singleton (it is read by every layer, at creation).
- A click beside an open panel (the outside catcher, SidebarWindow's own) is a left or right one,
  never the middle button: a middle click beside a panel does nothing, and on toile's canvas a middle
  drag there moves the view (the user's decision of 2026-12-02).
- Every popup (Popup, PopupWindow: a select's list) registers its rect with HudPopups, follows its
  moves while open, and leaves when it closes."""

import os
import re
import unittest
from pathlib import Path

CONFIG = Path(__file__).resolve().parents[1] / "config" / "quickshell"
HUD_JS = CONFIG / "Core" / "Utils" / "HudLayer.js"
RULES = CONFIG.parent / "hypr" / "windowrules.lua"
TOILE = Path(os.environ.get("TOILE") or Path.home() / "Projets" / "toile-beta").expanduser()
HUD_QML = CONFIG / "Core" / "Components" / "HudLayer.qml"
HUD_FOCUS = CONFIG / "Core" / "Services" / "HudFocus.qml"
# Minflair's own names on top of the split HUD (no order rule: 0, as `quickshell`).
ON_TOP = {"minflair-switcher", "minflair-overview-places", "minflair-overview-labels"}


def _code(text):
    return "\n".join(line.split("//", 1)[0] for line in text.splitlines())


def order_names():
    text = HUD_JS.read_text(encoding="utf-8")
    block = re.search(r"var ORDER = \{(.*?)\};", text, re.S).group(1)
    return dict((n, int(v)) for n, v in re.findall(r'"([a-z-]+)":\s*(\d+)', block))


def lua_layers(text):
    """{name: (order, blur)} of a Lua HUD_LAYERS table (`{ order = N, blur = B, names = { "a", ... } }`)."""
    block = re.search(r"HUD_LAYERS = \{(.*?)\n\}", text, re.S)
    assert block, "no HUD_LAYERS table"
    out = {}
    for order, blur, names in re.findall(r"\{ order = (\d+), blur = (true|false), names = \{([^}]*)\} \}", block.group(1)):
        for name in re.findall(r'"([a-z-]+)"', names):
            assert name not in out, f"{name} twice"
            out[name] = (int(order), blur == "true")
    return out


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


def uses(name):
    """The bodies (top level only) of every `name {` block in the QML, with where they are."""
    out = []
    for path in sorted(CONFIG.rglob("*.qml")):
        lines = _code(path.read_text(encoding="utf-8")).splitlines()
        for i, line in enumerate(lines):
            if re.match(r"\s*" + name + r"\s*\{\s*$", line):
                depth, body = 1, []
                for nxt in lines[i + 1:]:
                    if depth == 1:
                        body.append(nxt)
                    depth += nxt.count("{") - nxt.count("}")
                    if depth <= 0:
                        break
                out.append((f"{path.relative_to(CONFIG)}:{i + 1}", "\n".join(body)))
    return out


class HudLayerTests(unittest.TestCase):
    def test_one_set_of_names_and_orders(self):
        rules = lua_layers(RULES.read_text(encoding="utf-8"))
        order = order_names()
        self.assertEqual(order.pop("quickshell"), 0)
        self.assertEqual({n: o for n, (o, _) in rules.items()}, order, "windowrules.lua and HudLayer.js")
        self.assertEqual(rules["minflair-outside"], (40, False), "the catcher under everything, no blur")
        for name, (value, blur) in rules.items():
            if name.startswith("minflair-panel-") or name == "minflair-minimap":
                self.assertEqual((value, blur), (30, True), name)
            elif name.startswith("minflair-frame-"):
                self.assertEqual((value, blur), (20, True), name)
        for name in qml_names():
            if name in order:
                self.assertIn(name, rules)

    def test_the_top_band_never_animates_a_resize(self):
        # Split T6: the `quickshell` layer is the top band, sized to its capsule; `animation = "off"`
        # alone still animates a resize (its buffer stretched), as for the split's layers.
        text = RULES.read_text(encoding="utf-8")
        rule = re.search(r'hl\.layer_rule\(\{\s*match = \{ namespace = "quickshell" \},(.*?)\}\)', text, re.S)
        self.assertIsNotNone(rule, "the quickshell layer rule")
        self.assertRegex(rule.group(1), r"\bno_anim = true\b")
        # The frame's bands: one layer each, named in HUD_LAYERS (and HudLayer.js ORDER).
        names = qml_names()
        for name in ("minflair-frame-left", "minflair-frame-right", "minflair-frame-bottom"):
            self.assertIn(name, names, f"{name}: no layer of that name")
            self.assertIn(name, lua_layers(text))

    def test_toile_session_declares_the_same(self):
        session = TOILE / "lua" / "toile" / "session.lua"
        if not session.is_file():
            self.skipTest(f"no toile tree at {TOILE} (TOILE=...)")
        text = session.read_text(encoding="utf-8")
        if not re.search(r"HUD_LAYERS = \{", text):
            self.skipTest(f"{session} declares no HUD_LAYERS yet (a toile before the split; TOILE=...)")
        self.assertEqual(lua_layers(text), lua_layers(RULES.read_text(encoding="utf-8")),
                         f"{session} and windowrules.lua")

    def test_every_layer_name_has_its_order(self):
        order = order_names()
        names = qml_names()
        self.assertIn("minflair-switcher", names, "the scan sees the QML's names")
        for name, where in names.items():
            if name.startswith("minflair-"):
                self.assertTrue(name in order or name in ON_TOP, f"{where}: {name} has no order (HudLayer.js ORDER)")
        for name in ON_TOP:
            self.assertNotIn(name, order)

    def test_a_hud_layer_is_never_hidden(self):
        text = _code(HUD_QML.read_text(encoding="utf-8"))
        self.assertRegex(text, r"\n\s*visible:\s*true\s*\n", "HudLayer.qml binds visible: true")
        self.assertNotRegex(text, r"\bvisible:\s*(false|root\.|layerState\.(?!sized))", "only its screen item hides")
        for where, body in uses("HudLayer"):
            self.assertNotRegex(body, r"(?m)^\s*visible\s*:", f"{where}: a HudLayer is never hidden")

    def test_hud_focus_reads_no_other_singleton(self):
        singletons = {p.stem for p in CONFIG.rglob("*.qml") if "pragma Singleton" in p.read_text(encoding="utf-8")}
        self.assertIn("HudFocus", singletons)
        read = set(re.findall(r"\b([A-Z]\w+)\.", _code(HUD_FOCUS.read_text(encoding="utf-8"))))
        self.assertEqual(read & (singletons - {"HudFocus"}), set())

    def test_a_click_beside_a_panel_is_never_the_middle_button(self):
        desktop = _code((CONFIG / "Modules" / "Bar" / "Styles" / "Convex" / "ConvexDesktop.qml").read_text(encoding="utf-8"))
        self.assertEqual(len([w for w, _ in uses("HudLayer") if "ConvexDesktop" in w]), 1, "the outside catcher")
        catcher = desktop[desktop.index("HudLayer {"):desktop.index("ConvexExclusions {")]
        self.assertIn("layerName: Hud.OUTSIDE", catcher)
        self.assertEqual(re.findall(r"acceptedButtons:\s*([^\n]+)", catcher), ["Qt.LeftButton | Qt.RightButton"])
        self.assertIn("windows: (root.keyboardIn || root._grabWide) ? [root.keyboardLayer, root, outsideLayer, frameLeft, frameRight, frameBottom]"
                      ".concat(convexPanels.panelLayers", desktop,
                      "the catcher, the frame's and the panels' layers are in the panel's focus grab, the keyboard's layer first")
        sidebar = _code((CONFIG / "Core" / "Windows" / "SidebarWindow.qml").read_text(encoding="utf-8"))
        beside = re.search(r"MouseArea \{\s*anchors\.fill: parent\s*acceptedButtons: ([^\n]+)\n\s*enabled: root\.isOpen\s*onClicked: root\.close\(\)", sidebar)
        self.assertIsNotNone(beside, "SidebarWindow's click beside the panel")
        self.assertEqual(beside.group(1).strip(), "Qt.LeftButton | Qt.RightButton")

    def test_the_island_and_game_mode_ignore_a_middle_click_beside_a_panel(self):
        # Split T7, decision 6: in the island and game styles too, a simple middle click beside an
        # open panel does nothing (it closed it before).
        # Nothing else changes (review M8): the island's and the overlay's catchers keep every other
        # button (right, back, forward), game mode its left click only.
        for rel, start, buttons in (("Modules/Bar/BarOverlayWindow.qml", "id: dismissArea", "Qt.AllButtons & ~Qt.MiddleButton"),
                                    ("Core/Windows/OverlayWindow.qml", "onClicked: root.isOpen = false", "Qt.AllButtons & ~Qt.MiddleButton"),
                                    ("Modules/Bar/Styles/Gaming/GamingOverlay.qml", "anchors.topMargin: root.barHeight", "Qt.LeftButton")):
            text = _code((CONFIG / rel).read_text(encoding="utf-8"))
            i = text.index(start)
            block = text[text.rindex("MouseArea {", 0, i):text.index("}", i)]
            self.assertEqual(re.findall(r"acceptedButtons:\s*([^\n]+)", block), [buttons], rel)

    def test_the_drawer_room_holds_its_five_panels(self):
        # Decision 13: the drawer's layer keeps HudLayer.js DRAWER_ROOM while it shows, the largest of
        # its five panels' boxes (content + the drawer's padding and flares). Recomputed here from the
        # panels' own constants, so that a panel made larger moves the room with it.
        consts = {"Constants.sizeXs": 8, "Constants.sizeSm": 12, "Constants.sizeLg": 16, "Constants.size4Xl": 40}

        def props(rel):
            text = _code((CONFIG / rel).read_text(encoding="utf-8"))
            out = {}
            for name, value in re.findall(r"property int (\w+):\s*([\w.]+)\s*$", text, re.M):
                out[name] = consts.get(value, int(value) if value.isdigit() else None)
            return out

        js = HUD_JS.read_text(encoding="utf-8")
        room = re.search(r"var DRAWER_ROOM = \{ w: (\d+), h: (\d+) \};", js)
        self.assertIsNotNone(room)
        pad_x, pad_y = (16 + 16) * 2, 16 * 2  # (frameFlare + contentPadding) * 2, contentPadding * 2
        boxes = []
        for rel in ("Modules/Launcher/LauncherContent.qml", "Modules/Clipboard/ClipboardContent.qml"):
            p = props(rel)
            lst = p["maxVisibleItems"] * p["itemHeight"] + (p["maxVisibleItems"] - 1) * p["listSpacing"]
            extra = 200 if "Launcher" in rel else 0
            boxes.append((p["preferredContentWidth"] + pad_x, p["searchBarHeight"] + p["layoutSpacing"] + lst + extra + pad_y))
        w = props("Modules/WallpaperSelector/WallpaperSelectorContent.qml")
        boxes.append((w["visibleCards"] * w["cardItemWidth"] + (w["visibleCards"] - 1) * w["cardSpacing"] + pad_x,
                      w["searchBarHeight"] + w["layoutSpacing"] + w["cardItemHeight"] + pad_y))
        self.assertEqual((int(room.group(1)), int(room.group(2))), (max(b[0] for b in boxes), max(b[1] for b in boxes)), boxes)

    def test_every_popup_registers_its_rect(self):
        # A popup (a select's list) may spill past its panel: its rect must join the layer's input
        # region (HudPopups), or a click on it lands on the outside catcher and closes the panel.
        # A ToolTip takes no input.
        found = []
        for path in sorted(CONFIG.rglob("*.qml")):
            text = _code(path.read_text(encoding="utf-8"))
            if not re.search(r"(^|[\s:])(Popup|PopupWindow)\s*\{", text, re.M):
                continue
            found.append(path.name)
            where = path.relative_to(CONFIG)
            self.assertIn("HudPopups.show(", text, f"{where}: a popup that never registers its rect")
            self.assertIn("HudPopups.hide(", text, f"{where}: a popup that never leaves HudPopups")
            self.assertRegex(text, r"\.(x|y)Changed\.connect\(", f"{where}: the rect does not follow the list's moves")
        self.assertIn("ThemedSelect.qml", found, "the scan sees the selects")


if __name__ == "__main__":
    unittest.main()
