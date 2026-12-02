import QtQuick
import QtTest
import qs.Core
import qs.Core.Services
import "../../../config/quickshell/Modules/Toile"
import "../../../config/quickshell/Modules/Toile/minimap.js" as Mini

// MinimapHost with the fake ToileService (tests/toile/qml_stubs): how long the map stays (a used
// peek is held until dismissed, the overview keeps its rule), its menu's actions reaching toile,
// the enlarged map and its mask, the flares joining the bands. A held map never asks for a grab
// (toile would route every canvas gesture natively under it): it folds on the signs a click
// elsewhere leaves (the window's keyboard lost, a window focused, a camera move it did not ask).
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
            return ToileService.calls.filter((c) => c.verb !== "watch" && c.verb !== "presses").map((c) => c.verb);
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
            ToileService.placesMask = 0b10010;
            host.blocked = false;
            host.fullscreen = false;
            host.presence = 1;
            host.mode = "closed";
            tryVerify(() => host.map === null, 2000, "folded");
            compare(host.large, false);
            ToileService.calls = [];
            host.windowActive = true;
            host._ownMotion = false;
            host._ownMoved = false;
            host._lastCamRequestMs = NaN;
            host._menuClosedMs = NaN;
            mouseMove(bench, 5, 5);
        }

        function cleanup() {
            host.mode = "closed";
            Constants.durationFactor = 0;
        }

        function test_open_gate_holds_the_morph_until_its_layer_is_sized() {
            // Split T5: the map's own layer grows first (layerShown, at the enlarged map's size);
            // the morph waits for it (openGate), closing never does.
            verify(!host.layerShown, "folded: its layer 1 px");
            host.openGate = false;
            host.step("dwell");
            compare(host.mode, "peek");
            verify(host.layerShown, "its layer grows for it");
            wait(50);
            compare(host.map, null, "the morph waits for its layer");
            host.openGate = true;
            tryVerify(() => host.map !== null, 2000, "opened once sized");
            compare(host.maxSize.w, Mini.largeSize(1920, 1080).w + 8 + Constants.frameFlare);
            compare(host.maxSize.h, Mini.largeSize(1920, 1080).h + 8 + Constants.frameFlare);
            host.mode = "closed";
            tryVerify(() => host.map === null, 2000, "folded");
            verify(!host.layerShown, "its layer back to 1 px once folded");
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
            verify(host.wantsKeyboard, "the keyboard on demand");
            verify(!host.wantsGrab, "never a grab while merely held: toile's gestures go on");
            mouseMove(bench, 5, 5);
            wait(Mini.LEAVE_MS * 2);
            compare(host.mode, "held", "no leave timer after a camera move from the map");
            host.windowActive = false;     // a click on a window took the keyboard back
            compare(host.mode, "closed");
            verify(!host.wantsKeyboard);
        }

        function test_held_map_folds_when_a_window_is_focused() {
            openPeek();
            mouseClick(host.map, 150, 100);
            compare(host.mode, "held");
            // During the glide the map started, a focus change is toile's own doing.
            ToileService.viewMoved();
            HyprlandService.windowActivated("5a1b2c");
            compare(host.mode, "held", "ignored while the map's own motion runs");
            wait(Mini.OWN_REST_GUARD_MS + 20);
            ToileService.viewRest();
            HyprlandService.windowActivated("5a1b2c");
            compare(host.mode, "closed", "a click on a window, the shell never had the keyboard");
        }

        function test_held_map_folds_on_a_camera_move_it_did_not_ask() {
            openPeek();
            mouseClick(host.map, 150, 100);
            compare(host.mode, "held");
            ToileService.viewMoved();       // the map's glide: its own
            compare(host.mode, "held");
            wait(Mini.OWN_REST_GUARD_MS + 20);
            ToileService.viewRest();
            // A pan with the pointer on the map is no sign (a gesture over the map is not toile's).
            mouseMove(host.map, 150, 100);
            tryCompare(host, "hovered", true, 1000);
            ToileService.viewMoved();
            compare(host.mode, "held");
            ToileService.viewRest();
            // A pan, a swipe or a pinch on the canvas, the pointer off the map: a click elsewhere.
            mouseMove(bench, 5, 5);
            tryCompare(host, "hovered", false, 1000);
            ToileService.viewMoved();
            compare(host.mode, "closed");
        }

        function test_a_rest_right_after_a_request_keeps_the_motion_the_maps() {
            openPeek();
            mouseClick(host.map, 150, 100);
            mouseMove(bench, 5, 5);
            tryCompare(host, "hovered", false, 1000);
            // The previous command's rest, arriving just after the next command was sent.
            ToileService.viewRest();
            ToileService.viewMoved();
            compare(host.mode, "held");
        }

        function test_keyboard_handed_back_after_the_menu_is_no_click() {
            openPeek();
            mouseClick(host.map, 150, 100, Qt.RightButton);
            verify(host.menuOpen);
            verify(host.wantsGrab, "the open menu: a short-lived grab");
            compare(host.mode, "held");
            mouseClick(findChild(host.map, "minimapMenuRow_large"), 10, 10);
            verify(!host.menuOpen);
            verify(!host.wantsGrab, "released with the menu");
            host.windowActive = false;      // Hyprland hands the keyboard back as the grab ends
            compare(host.mode, "held");
            host.windowActive = true;
            wait(Mini.GRAB_SETTLE_MS + 50);
            mouseMove(host.map, 150, 100);
            tryCompare(host, "hovered", true, 1000);
            host.windowActive = false;
            compare(host.mode, "held", "the pointer still on the map: no click elsewhere");
            host.windowActive = true;
            mouseMove(bench, 5, 5);
            tryCompare(host, "hovered", false, 1000);
            host.windowActive = false;
            compare(host.mode, "closed");
        }

        function test_held_map_leases_presses_and_folds_on_one() {
            openPeek();
            compare(ToileService.pressers, 0, "a peek leases nothing");
            mouseClick(host.map, 150, 100);
            compare(host.mode, "held");
            compare(ToileService.pressers, 1, "held: toile's presses leased");
            // A press during the map's own glide, or with the pointer on the map: no sign.
            ToileService.viewMoved();
            mouseMove(bench, 5, 5);
            tryCompare(host, "hovered", false, 1000);
            ToileService.press();
            compare(host.mode, "held", "the map's own glide runs");
            wait(Mini.OWN_REST_GUARD_MS + 20);
            ToileService.viewRest();
            mouseMove(host.map, 150, 100);
            tryCompare(host, "hovered", true, 1000);
            ToileService.press();
            compare(host.mode, "held", "the pointer on the map");
            // A click on the active window or the empty canvas: toile's press.
            mouseMove(bench, 5, 5);
            tryCompare(host, "hovered", false, 1000);
            ToileService.press();
            compare(host.mode, "closed");
            compare(ToileService.pressers, 0, "released at the fold");
            const leases = ToileService.calls.filter((c) => c.verb === "presses").map((c) => c.on);
            compare(leases, [true, false]);
        }

        function test_presses_only_while_held() {
            host.step("toggle");
            tryVerify(() => host.map !== null, 2000);
            mouseClick(host.map, 150, 100);
            compare(host.mode, "pinned");
            compare(ToileService.pressers, 0, "a pinned map leases nothing");
            host.mode = "closed";
            ToileService.overview = true;
            tryVerify(() => host.map !== null, 2000);
            mouseClick(host.map, 150, 100);
            compare(ToileService.pressers, 0, "nor the overview's");
            ToileService.overview = false;
            // Held then denied (toile gone, fullscreen): released.
            mouseMove(bench, 5, 5);
            openPeek();
            mouseClick(host.map, 150, 100);
            compare(ToileService.pressers, 1);
            host.allowed = false;
            compare(ToileService.pressers, 0);
            host.allowed = true;
        }

        function test_a_request_that_moves_nothing_is_no_motion() {
            openPeek();
            mouseClick(host.map, 150, 100);    // toile already there: no view, no rest
            mouseMove(bench, 5, 5);
            tryCompare(host, "hovered", false, 1000);
            HyprlandService.windowActivated("5a1b2c");
            compare(host.mode, "held", "just asked: its motion may be on its way");
            wait(Mini.OWN_START_MS + 30);
            HyprlandService.windowActivated("5a1b2c");
            compare(host.mode, "closed", "nothing moved: not the map's motion any more");
        }

        function test_keyboard_only_for_a_transient_map() {
            openPeek();
            verify(host.wantsKeyboard, "peek");
            host.mode = "closed";
            tryVerify(() => host.map === null, 2000);
            host.step("toggle");
            tryVerify(() => host.map !== null, 2000);
            verify(!host.wantsKeyboard, "pinned: no keyboard (a click on the bar would take it)");
            mouseClick(host.map, 150, 100, Qt.RightButton);
            verify(host.wantsKeyboard, "its menu: the keyboard");
            host.map.closeMenu();
            verify(!host.wantsKeyboard);
            host.mode = "closed";
            tryVerify(() => host.map === null, 2000);
            ToileService.overview = true;
            tryVerify(() => host.map !== null, 2000);
            verify(!host.wantsKeyboard, "overview: none");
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
            verify(!host.wantsGrab);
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
            verify(host.wantsGrab);
            const row = findChild(host.map, "minimapMenuRow_forget");
            verify(row && row.visible);
            mouseClick(row, 10, 10);
            compare(ToileService.calls.filter((x) => x.verb === "forget").length, 0, "asks to confirm first");
            const confirm = findChild(host.map, "minimapMenuRow_forget");
            compare(confirm.children[0].text, "Confirmer la suppression");
            verify(host.menuOpen);
            mouseClick(confirm, 10, 10);
            const c = ToileService.calls.filter((x) => x.verb === "forget");
            compare(c.length, 1);
            compare(c[0].n, 2);
            verify(!host.menuOpen);
            compare(host.mode, "held");
        }

        function test_save_a_place_here_reaches_toile() {
            openPeek();
            mouseClick(host.map, 150, 100, Qt.RightButton);
            compare(host.mode, "held");
            mouseClick(findChild(host.map, "minimapMenuRow_save"), 10, 10);
            const c = ToileService.calls.filter((x) => x.verb === "save");
            compare(c.length, 1);
            compare(c[0].n, 1);
            const want = Mini.toCanvas({ x: 150, y: 100 }, host.map.shown);
            fuzzyCompare(c[0].x, want.x, 1 / host.map.shown.s);
            fuzzyCompare(c[0].y, want.y, 1 / host.map.shown.s);
            ToileService.placesMask = 0x1ff;
            mouseClick(host.map, 150, 100, Qt.RightButton);
            mouseClick(findChild(host.map, "minimapMenuRow_save"), 10, 10);
            compare(ToileService.calls.filter((x) => x.verb === "save").length, 1, "nine saved: disabled");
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
            verify(host.wantsGrab);
            host.dismiss();
            verify(!host.menuOpen);
            compare(host.mode, "pinned");
            verify(!host.wantsGrab);
        }

        function test_a_sidebar_closes_a_pinned_maps_menu() {
            host.step("toggle");
            tryVerify(() => host.map !== null, 2000);
            mouseClick(host.map, 150, 100, Qt.RightButton);
            verify(host.wantsGrab);
            host.blocked = true;
            compare(host.mode, "pinned", "a pinned map stays");
            verify(!host.menuOpen, "its menu does not");
            verify(!host.wantsGrab);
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

        // A real fullscreen window: inert at once, drawn while the frame leaves (riding its
        // presence: glued to the right band, sliding down past the bottom edge), folded once gone.
        function test_leaves_with_the_frame_for_a_fullscreen_window() {
            const r = Constants.frameRadius;
            const surface = findChild(host, "minimapSurface");
            const flare = findChild(host, "minimapFlareRight");
            openPeek();
            mouseClick(host.map, 150, 100);
            compare(host.mode, "held");
            compare(ToileService.pressers, 1);
            host.fullscreen = true;
            compare(host.mode, "held", "still drawn: the frame has not moved yet");
            verify(host.map !== null);
            compare(host.maskRegion, null, "nothing of input at once");
            compare(host.cornerRegion, null);
            verify(!host.wantsKeyboard && !host.wantsGrab);
            compare(ToileService.pressers, 0, "the lease goes at once");
            host.presence = 0.5;
            fuzzyCompare(host._rideX, (8 + r) * 0.5, 1e-9);
            fuzzyCompare(host._rideY, (180 + 8 + r) * 0.5, 1e-9);
            let p = surface.mapToItem(host, 0, 0);
            fuzzyCompare(p.x, 1912 - 288 + (8 + r) * 0.5, 0.01);
            fuzzyCompare(p.y, 1072 - 180 + (180 + 8 + r) * 0.5, 0.01);
            // The flare rides with it, still on the map's top-right corner.
            const f = flare.mapToItem(host, flare.width, flare.height);
            fuzzyCompare(f.x, p.x + 288, 0.01);
            fuzzyCompare(f.y, p.y, 0.01);
            // A half-turn (the window left fullscreen before the frame was gone): back, live again.
            host.fullscreen = false;
            host.presence = 1;
            compare(host.mode, "held");
            p = surface.mapToItem(host, 0, 0);
            fuzzyCompare(p.y, 1072 - 180, 0.01);
            verify(host.maskRegion !== null);
            compare(ToileService.pressers, 1);
            // Gone: past the bottom edge, then folded at once.
            host.fullscreen = true;
            host.presence = 0.001;
            verify(surface.mapToItem(host, 0, 0).y > 1072 - 180);
            host.presence = 0;
            compare(host.mode, "closed");
            tryVerify(() => host.map === null, 2000);
            // At rest under the window: MOD + X does nothing, the corner is inert.
            ToileService.hudCommand("minimap");
            compare(host.mode, "closed");
            compare(host.cornerRegion, null);
            host.fullscreen = false;
            host.presence = 1;
            verify(host.cornerRegion !== null);
        }

        function test_an_open_menu_closes_at_once_for_a_fullscreen_window() {
            openPeek();
            mouseClick(host.map, 150, 100, Qt.RightButton);
            verify(host.menuOpen);
            host.fullscreen = true;
            verify(!host.menuOpen);
            verify(!host.wantsGrab);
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
            compare(right.width, Constants.frameFlare);
            compare(right.height, Constants.frameFlare);
            // ... and left of its bottom-left corner, on the bottom band (1072).
            compare(bottom.x + bottom.width, 1912 - 288);
            compare(bottom.y + bottom.height, 1072);
            compare(bottom.width, Constants.frameFlare);
            compare(bottom.height, Constants.frameFlare);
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
            // The open corner is the frame's (the windows' radius), the panel concentric inside the band.
            compare(findChild(host, "minimapSurface").radius, Constants.frameRadius);
            compare(findChild(host.map, "minimapPanelFill").radius, Constants.frameRadius - 8);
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
