import QtQuick
import QtTest
import qs.Core
import qs.Core.Services
import "../../../config/quickshell/Modules/Toile"
import "../../../config/quickshell/Modules/Toile/minimap.js" as Mini

// MinimapHost with the fake ToileService (tests/toile/qml_stubs): how long the map stays (a used
// peek is held until dismissed, the overview keeps its rule), its menu's actions reaching toile,
// the enlarged map and its mask, the flares joining the bands.
Item {
    id: bench

    readonly property var scene0: ({
        serial: 1,
        view: { x: 0, y: 0, zoom: 1, w: 1920, h: 1080 },
        target: { x: 0, y: 0, zoom: 1 },
        current: 2,
        places: [{ n: 2, x: 3000, y: 1000, zoom: 1 }, { n: 5, x: -2000, y: -1000, zoom: 0.5 }],
        windows: [
            { x: 0, y: 0, w: 1920, h: 1080, f: true, m: false },
            { x: 3000, y: 0, w: 1000, h: 500, f: false, m: true }
        ]
    })

    width: 1920
    height: 1080

    MinimapHost {
        id: host

        anchors.fill: parent
        allowed: true
        bezelSize: 8
    }

    TestCase {
        name: "MinimapHost"
        when: windowShown

        function verbs() {
            return ToileService.calls.filter((c) => c.verb !== "watch").map((c) => c.verb);
        }

        // Opened by a dwell, settled.
        function openPeek() {
            host.step("dwell");
            compare(host.mode, "peek");
            tryVerify(() => host.map !== null, 2000, "map loaded");
            // Settled: the slot whole, the map at its corner.
            tryVerify(() => {
                const p = host.map.mapToItem(host, 0, 0);
                return host.map.parent.opacity === 1 && host.map.parent.scale === 1 && Math.abs(p.x + host.map.width - 1912) < 0.01
                    && Math.abs(p.y + host.map.height - 1072) < 0.01 && host.maskRegion !== null && host.maskRegion.h === Math.ceil(host.map.height);
            }, 2000, "settled");
        }

        function init() {
            Constants.durationFactor = 0;
            ToileService.overview = false;
            ToileService.scene = bench.scene0;
            ToileService.view = bench.scene0.view;
            ToileService.currentPlace = 2;
            host.blocked = false;
            host.mode = "closed";
            tryVerify(() => host.map === null, 2000, "folded");
            compare(host.large, false);
            ToileService.calls = [];
            mouseMove(bench, 5, 5);
        }

        function cleanup() {
            host.mode = "closed";
            Constants.durationFactor = 0;
        }

        function test_unused_peek_folds_on_leave() {
            openPeek();
            tryCompare(host, "mode", "closed", 2000);
        }

        function test_used_peek_is_held_until_a_click_elsewhere() {
            openPeek();
            mouseClick(host.map, 150, 100);
            compare(verbs(), ["center"]);
            compare(host.mode, "held");
            verify(host.wantsFocus, "the keyboard and the click-outside grab");
            mouseMove(bench, 5, 5);
            wait(Mini.LEAVE_MS * 2);
            compare(host.mode, "held", "no leave timer after a camera move from the map");
            host.dismiss();     // ConvexDesktop: the focus grab cleared
            compare(host.mode, "closed");
            verify(!host.wantsFocus);
        }

        function test_escape_dismisses_a_held_map() {
            openPeek();
            mouseWheel(host.map, 150, 100, 0, 120);
            tryVerify(() => verbs().indexOf("zoom") >= 0, 1000);
            compare(host.mode, "held", "a zoom is a camera move too");
            tryVerify(() => host.map.activeFocus, 1000, "the map has the keyboard");
            keyClick(Qt.Key_Escape);
            compare(host.mode, "closed");
        }

        function test_a_pin_click_holds_the_map_too() {
            openPeek();
            mouseClick(findChild(host.map, "minimapPin5"), 7, 7);
            compare(verbs(), ["goto"]);
            compare(host.mode, "held");
        }

        function test_overview_keeps_its_rule() {
            ToileService.overview = true;
            compare(host.mode, "overview");
            tryVerify(() => host.map !== null, 2000);
            mouseClick(host.map, 150, 100);
            compare(host.mode, "overview", "opened by the overview: unchanged by a use");
            verify(!host.wantsFocus);
            mouseMove(bench, 5, 5);
            ToileService.overview = false;
            compare(host.mode, "closed");
        }

        function test_place_menu_forgets_the_place() {
            openPeek();
            const pin = findChild(host.map, "minimapPin2");
            mouseClick(pin, 7, 7, Qt.RightButton);
            verify(host.menuOpen);
            compare(host.mode, "held", "opening the menu is a use");
            verify(host.wantsFocus);
            const row = findChild(host.map, "minimapMenuRow_forget");
            verify(row && row.visible);
            mouseClick(row, 10, 10);
            const c = ToileService.calls.filter((x) => x.verb === "forget");
            compare(c.length, 1);
            compare(c[0].n, 2);
            verify(!host.menuOpen);
            compare(host.mode, "held");
        }

        function test_place_menu_goes_there() {
            openPeek();
            mouseClick(findChild(host.map, "minimapPin5"), 7, 7, Qt.RightButton);
            mouseClick(findChild(host.map, "minimapMenuRow_goto"), 10, 10);
            compare(verbs(), ["goto"]);
            compare(ToileService.calls[ToileService.calls.length - 1].n, 5);
        }

        function test_dismiss_with_a_menu_on_a_pinned_map_closes_the_menu_only() {
            host.step("toggle");
            compare(host.mode, "pinned");
            tryVerify(() => host.map !== null, 2000);
            mouseClick(host.map, 150, 100, Qt.RightButton);
            verify(host.menuOpen);
            verify(host.wantsFocus);
            host.dismiss();
            verify(!host.menuOpen);
            compare(host.mode, "pinned");
            verify(!host.wantsFocus);
        }

        function test_menu_pins_and_unpins() {
            openPeek();
            mouseClick(host.map, 150, 100, Qt.RightButton);
            const pinRow = findChild(host.map, "minimapMenuRow_pin");
            compare(pinRow.children[0].text, "Épingler la carte");
            mouseClick(pinRow, 10, 10);
            compare(host.mode, "pinned");
            mouseClick(host.map, 150, 100, Qt.RightButton);
            compare(findChild(host.map, "minimapMenuRow_pin").children[0].text, "Détacher la carte");
            mouseClick(findChild(host.map, "minimapMenuRow_pin"), 10, 10);
            compare(host.mode, "held", "unpinned: kept until a click elsewhere");
        }

        function test_enlarge_morphs_and_back() {
            Constants.durationFactor = 1;
            mouseMove(bench, 1915, 1075);   // in the corner: a peek stays while its morph runs
            tryCompare(host, "hovered", true, 1000);
            openPeek();
            tryVerify(() => host.maskRegion !== null && host.maskRegion.w === 288 && host.maskRegion.h === 180, 2000, "open");
            const big = Mini.largeSize(1920, 1080);
            mouseClick(host.map, 150, 100, Qt.RightButton);
            const row = findChild(host.map, "minimapMenuRow_large");
            compare(row.children[0].text, "Agrandir la carte");
            mouseClick(row, 10, 10);
            verify(host.large);
            compare(host.mode, "held");
            verify(host.resizing, "animated");
            compare(JSON.stringify(host.maskRegion), JSON.stringify({ x: 1912 - big.w, y: 1072 - big.h, w: big.w, h: big.h }),
                "the larger size from the first frame");
            verify(host.map.width < big.w, "growing");
            tryCompare(host, "resizing", false, 2000);
            compare(host.map.width, big.w);
            compare(host.map.height, big.h);
            compare(JSON.stringify(host.maskRegion), JSON.stringify({ x: 1912 - big.w, y: 1072 - big.h, w: big.w, h: big.h }));
            // Anchored at the corner.
            const p = host.map.mapToItem(host, 0, 0);
            compare(p.x + host.map.width, 1912);
            compare(p.y + host.map.height, 1072);
            // F reduces it again (the map has the keyboard: held).
            tryVerify(() => host.map.activeFocus, 1000);
            keyClick(Qt.Key_F);
            verify(!host.large);
            verify(host.resizing);
            compare(JSON.stringify(host.maskRegion), JSON.stringify({ x: 1912 - big.w, y: 1072 - big.h, w: big.w, h: big.h }),
                "still the larger size while it shrinks");
            tryCompare(host, "resizing", false, 2000);
            compare(host.map.width, 288);
            compare(JSON.stringify(host.maskRegion), JSON.stringify({ x: 1624, y: 892, w: 288, h: 180 }));
        }

        function test_the_size_button_enlarges() {
            openPeek();
            mouseMove(host.map, 150, 100);
            const button = findChild(host.map, "minimapSizeArea");
            tryVerify(() => button.enabled, 1000, "shown while hovered");
            mouseClick(button, 11, 11);
            verify(host.large);
            compare(verbs(), [], "the button alone: no camera request");
            compare(host.mode, "held");
        }

        function test_a_folded_map_comes_back_normal_size() {
            openPeek();
            host.setLarge(true);
            compare(host.map.width, Mini.largeSize(1920, 1080).w, "instant with the animations off");
            host.step("block");
            compare(host.mode, "closed");
            tryVerify(() => host.map === null, 2000);
            compare(host.large, false);
            openPeek();
            compare(host.map.width, 288);
        }

        function test_flares_join_the_bands() {
            const right = findChild(host, "minimapFlareRight");
            const bottom = findChild(host, "minimapFlareBottom");
            verify(!right.visible && !bottom.visible, "nothing when folded");
            openPeek();
            verify(right.visible && bottom.visible);
            compare(right.scale, 1);
            // Above the map's top-right corner, against the right band (1912) ...
            compare(right.x + right.width, 1912);
            compare(right.y + right.height, 1072 - 180);
            compare(right.width, Mini.FLARE_H);
            compare(right.height, Mini.FLARE_W);
            // ... and left of its bottom-left corner, on the bottom band (1072).
            compare(bottom.x + bottom.width, 1912 - 288);
            compare(bottom.y + bottom.height, 1072);
            compare(bottom.width, Mini.FLARE_W);
            // Never in the mask: the mask is the map alone.
            compare(JSON.stringify(host.maskRegion), JSON.stringify({ x: 1624, y: 892, w: 288, h: 180 }));
            host.mode = "closed";
            tryVerify(() => !right.visible && !bottom.visible, 2000);
        }

        function test_panel_inside_the_frame_band() {
            openPeek();
            const panel = findChild(host.map, "minimapPanel");
            compare(panel.x, 8);
            compare(panel.y, 8);
            compare(panel.width, 280);
            compare(findChild(host.map, "minimapPanelFill").radius, 16);
            // The fit lies in the panel, within its 12 px padding.
            const w = Mini.worldBounds(bench.scene0, bench.scene0.view, null, false);
            const a = Mini.toMini({ x: w.x, y: w.y }, host.map.shown);
            const b = Mini.toMini({ x: w.x + w.w, y: w.y + w.h }, host.map.shown);
            verify(a.x >= 19.99 && a.y >= 19.99 && b.x <= 276.01 && b.y <= 168.01, JSON.stringify([a, b]));
        }

        function test_nothing_at_rest_when_held() {
            openPeek();
            mouseClick(host.map, 150, 100);
            mouseMove(bench, 5, 5);
            wait(50);
            compare(host.mode, "held");
            verify(!findChild(host.map, "minimapLongPressTimer").running);
            verify(!host.resizing);
        }
    }
}
