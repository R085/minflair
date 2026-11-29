import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Toile"
import "../../../config/quickshell/Modules/Toile/minimap.js" as Mini

// Minimap (the content): what it draws for a scene, and which requests each input gives. A
// click centres (glide), a window click centres on the window, the camera drag sends at most one
// command per 33 ms plus a last one at the release, the wheel zooms by 1.1 a notch, a two-finger
// scroll pans, a pin click goes to the place, a pin drag sends nothing before the release and is
// cancelled by a right click or a release off the map; nothing runs at rest.
Item {
    id: bench

    readonly property var view0: ({ x: 0, y: 0, zoom: 1, w: 1920, h: 1080 })
    readonly property var scene0: ({
        serial: 1,
        view: view0,
        target: { x: 0, y: 0, zoom: 1 },
        current: 2,
        places: [{ n: 2, x: 3000, y: 1000, zoom: 1 }, { n: 5, x: -2000, y: -1000, zoom: 0.5 }],
        windows: [
            { x: 0, y: 0, w: 1920, h: 1080, f: true, m: false },
            { x: 3000, y: 0, w: 1000, h: 500, f: false, m: true }
        ]
    })
    property var centers: []
    property var zooms: []
    property var gotos: []
    property var moves: []

    width: 400
    height: 300

    Minimap {
        id: map

        x: 50
        y: 50
        animMs: 0
        scene: bench.scene0
        view: bench.view0
        currentPlace: 2
        onCenterRequested: (cx, cy, glide) => bench.centers.push({ x: cx, y: cy, glide: glide, t: Date.now() })
        onZoomRequested: (f, cx, cy) => bench.zooms.push({ f: f, x: cx, y: cy, t: Date.now() })
        onGotoRequested: (n) => bench.gotos.push(n)
        onPlaceMoveRequested: (n, cx, cy) => bench.moves.push({ n: n, x: cx, y: cy })
    }

    TestCase {
        name: "Minimap"
        when: windowShown

        function mini(p) {
            return Mini.toMini(p, map.shown);
        }

        function cameraCentre() {
            const cam = findChild(map, "minimapCamera");
            return { x: cam.x + cam.width / 2, y: cam.y + cam.height / 2 };
        }

        function init() {
            map.enabled = true;
            map.moving = false;
            map.view = bench.view0;
            map.scene = bench.scene0;
            map.currentPlace = 2;
            map._pinOverride = null;     // a drop of an earlier test, never confirmed by a scene
            bench.centers = [];
            bench.zooms = [];
            bench.gotos = [];
            bench.moves = [];
            mouseMove(bench, 5, 5);
            wait(60);   // past the 33 ms bound of the previous test
        }

        function test_draws_the_scene() {
            compare(map.width, 288);
            compare(map.height, 180);
            const cam = findChild(map, "minimapCamera");
            verify(cam.visible);
            const tl = mini({ x: 0, y: 0 });
            const br = mini({ x: 1920, y: 1080 });
            fuzzyCompare(cam.x, tl.x, 0.01);
            fuzzyCompare(cam.width, br.x - tl.x, 0.01);
            // Everything inside the 12 px padding.
            const w = Mini.worldBounds(bench.scene0, bench.view0, null, false);
            const a = mini({ x: w.x, y: w.y });
            const b = mini({ x: w.x + w.w, y: w.y + w.h });
            verify(a.x >= 11.99 && a.y >= 11.99 && b.x <= 276.01 && b.y <= 168.01, JSON.stringify([a, b]));
            // Pins: 14 px, current in accent, the others muted.
            const p2 = findChild(map, "minimapPin2");
            const p5 = findChild(map, "minimapPin5");
            verify(p2 && p5);
            compare(p2.width, 14);
            const c2 = mini({ x: 3960, y: 1540 });
            fuzzyCompare(p2.x + 7, c2.x, 0.01);
            fuzzyCompare(p2.y + 7, c2.y, 0.01);
            const c5 = mini(Mini.placeCentre({ x: -2000, y: -1000, zoom: 0.5 }, 1920, 1080));
            fuzzyCompare(p5.x + 7, c5.x, 0.01);
            verify(Qt.colorEqual(p2.children[0].color, map.accentColor));
            verify(Qt.colorEqual(p5.children[0].color, map.mutedColor));
            compare(p2.children[1].textFormat, Text.PlainText);
            compare(p2.children[1].text, "2");
        }

        function test_tiny_window_and_camera_keep_a_minimum() {
            map.scene = { serial: 2, view: bench.view0, target: { x: 0, y: 0, zoom: 1 }, current: 0, places: [],
                windows: [{ x: 0, y: 0, w: 1920, h: 1080, f: true, m: false }, { x: 1e6, y: 1e6, w: 1, h: 1, f: false, m: false }] };
            const cam = findChild(map, "minimapCamera");
            verify(cam.width >= 10 && cam.height >= 6, cam.width + "x" + cam.height);
            // The whole world fits: the window at 1e6 is on the map, at least 3 x 3.
            let tiny = null;
            for (let i = 0; i < map.children.length; i++) {
                const c = map.children[i];
                if (c.border && c.width >= 2.99 && c.width <= 3.01 && c.height >= 2.99 && c.height <= 3.01)
                    tiny = c;
            }
            verify(tiny !== null, "a 3 x 3 window");
            verify(tiny.x >= 0 && tiny.x + 3 <= 288.01 && tiny.y >= 0 && tiny.y + 3 <= 180.01);
        }

        function test_click_glides_there() {
            // A point outside every window.
            const c = mini({ x: 2500, y: 1500 });
            mouseClick(map, c.x, c.y);
            compare(bench.centers.length, 1);
            const got = bench.centers[0];
            verify(got.glide);
            fuzzyCompare(got.x, 2500, 1 / map.shown.s);
            fuzzyCompare(got.y, 1500, 1 / map.shown.s);
            compare(bench.zooms.length, 0);
        }

        function test_click_on_a_window_centres_on_it() {
            const c = mini({ x: 3100, y: 100 });
            mouseClick(map, c.x, c.y);
            compare(bench.centers.length, 1);
            compare(bench.centers[0].x, 3500);
            compare(bench.centers[0].y, 250);
            verify(bench.centers[0].glide);
        }

        function test_target_outline_while_moving_only() {
            const target = findChild(map, "minimapTarget");
            const c = mini({ x: 3100, y: 100 });
            mouseClick(map, c.x, c.y);
            verify(!target.visible, "not moving yet");
            map.moving = true;
            verify(target.visible, "dashed target while gliding");
            const t = mini({ x: 3500 - 960, y: 250 - 540 });
            fuzzyCompare(target.x, t.x, 0.01);
            map.moving = false;
            verify(!target.visible, "gone at rest");
            map.moving = true;
            verify(!target.visible, "a later move has no stale target");
            map.moving = false;
        }

        function test_camera_drag_is_bounded_and_ends_exactly() {
            const start = cameraCentre();
            mousePress(map, start.x, start.y);
            // 10 moves in a burst: at most one command before the release.
            for (let i = 1; i <= 10; i++)
                mouseMove(map, start.x + 2 * i, start.y + i, 0);
            const during = bench.centers.length;
            verify(during <= 2, "burst: " + during);
            mouseRelease(map, start.x + 30, start.y + 12);
            const last = bench.centers[bench.centers.length - 1];
            verify(!last.glide);
            const want = Mini.toCanvas({ x: start.x + 30, y: start.y + 12 }, map.shown);
            const cam = Mini.viewCentre(bench.view0);
            // The grab point stays under the pointer: the camera centre moves by the pointer's travel.
            const moved = Mini.toCanvas({ x: start.x, y: start.y }, map.shown);
            fuzzyCompare(last.x, cam.x + (want.x - moved.x), 1 / map.shown.s);
            fuzzyCompare(last.y, cam.y + (want.y - moved.y), 1 / map.shown.s);
            // Every command but the release's is >= 33 ms after the one before.
            for (let j = 1; j < bench.centers.length - 1; j++)
                verify(bench.centers[j].t - bench.centers[j - 1].t >= 32, "gap " + j);
            verify(!findChild(map, "minimapSendTimer").running, "no timer after the release");
            compare(bench.zooms.length, 0);
        }

        function test_slow_camera_drag_rate() {
            const start = cameraCentre();
            mousePress(map, start.x, start.y);
            const t0 = Date.now();
            for (let i = 1; i <= 20; i++)
                mouseMove(map, start.x + i, start.y, 10);
            const elapsed = Date.now() - t0;
            const before = bench.centers.length;
            verify(before >= 2, "it sends while dragging: " + before);
            verify(before <= Math.floor(elapsed / 33) + 2, before + " in " + elapsed + " ms");
            mouseRelease(map, start.x + 20, start.y);
            compare(bench.centers.length, before + 1, "one more at the release");
        }

        function test_drag_freezes_the_fit() {
            const s0 = map.shown.s;
            const start = cameraCentre();
            mousePress(map, start.x, start.y);
            mouseMove(map, start.x + 10, start.y, 0);
            // toile answers: the view goes far away; the map does not refit under the pointer.
            map.moving = true;
            map.view = { x: 50000, y: 0, zoom: 1, w: 1920, h: 1080 };
            compare(map.shown.s, s0, "frozen while pressed");
            mouseRelease(map, start.x + 10, start.y);
            verify(map.shown.s < s0, "grows after the release");
            map.moving = false;
        }

        function test_world_only_grows_while_moving() {
            map.moving = true;
            const s0 = map.shown.s;
            map.scene = { serial: 3, view: bench.view0, target: { x: 0, y: 0, zoom: 1 }, current: 0, places: [], windows: [] };
            compare(map.shown.s, s0, "no shrink while moving");
            map.moving = false;
            verify(map.shown.s > s0, "fits again at rest");
        }

        function test_wheel_zooms_by_one_notch() {
            const c = mini({ x: 960, y: 540 });
            mouseWheel(map, c.x, c.y, 0, 120);
            compare(bench.zooms.length, 1);
            fuzzyCompare(bench.zooms[0].f, 1.1, 1e-9);
            fuzzyCompare(bench.zooms[0].x, 960, 1 / map.shown.s);
            fuzzyCompare(bench.zooms[0].y, 540, 1 / map.shown.s);
            mouseWheel(map, c.x, c.y, 0, -120);
            tryVerify(() => bench.zooms.length === 2, 200);
            fuzzyCompare(bench.zooms[1].f, 1 / 1.1, 1e-9);
            verify(bench.zooms[1].t - bench.zooms[0].t >= 32, "bounded");
            // Eighth notches add up to one notch.
            wait(60);
            for (let i = 0; i < 7; i++)
                mouseWheel(map, c.x, c.y, 0, 15);
            wait(60);
            compare(bench.zooms.length, 2, "7/8 of a notch: nothing");
            mouseWheel(map, c.x, c.y, 0, 15);
            tryVerify(() => bench.zooms.length === 3, 200);
            fuzzyCompare(bench.zooms[2].f, 1.1, 1e-9);
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000, "the burst ends");
            compare(bench.centers.length, 0);
        }

        function test_wheel_zooms_around_the_view_centre_not_the_pointer() {
            bench.zooms = [];
            const p = mini({ x: 100, y: 80 });
            mouseWheel(map, p.x, p.y, 0, 120);
            compare(bench.zooms.length, 1);
            fuzzyCompare(bench.zooms[0].x, 960, 1 / map.shown.s);
            fuzzyCompare(bench.zooms[0].y, 540, 1 / map.shown.s);
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
        }

        function test_zoom_anchor_follows_an_offset_zoomed_view_for_wheel_and_pinch() {
            map.view = { x: 5000, y: -3000, zoom: 0.5, w: 1920, h: 1080 };
            const want = Mini.viewCentre(map.view);
            bench.zooms = [];
            map._wheel({ pixelDelta: Qt.point(0, 0), angleDelta: Qt.point(0, 240), x: 1, y: 1, accepted: false });
            tryVerify(() => bench.zooms.length >= 1, 200);
            fuzzyCompare(bench.zooms[0].x, want.x, 1e-6);
            fuzzyCompare(bench.zooms[0].y, want.y, 1e-6);
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
            wait(40);
            bench.zooms = [];
            map._pinch(1.5);
            tryVerify(() => bench.zooms.length === 1, 200);
            fuzzyCompare(bench.zooms[0].f, 1.5, 1e-9);
            fuzzyCompare(bench.zooms[0].x, want.x, 1e-6);
            fuzzyCompare(bench.zooms[0].y, want.y, 1e-6);
            map.view = bench.view0;
        }

        function test_two_finger_scroll_pans() {
            const s = map.shown.s;
            const ev = { pixelDelta: Qt.point(10, -4), angleDelta: Qt.point(0, 0), x: 100, y: 100, accepted: false };
            map._wheel(ev);
            verify(ev.accepted);
            compare(bench.centers.length, 1);
            verify(!bench.centers[0].glide);
            fuzzyCompare(bench.centers[0].x, 960 - 10 / s, 1e-6);
            fuzzyCompare(bench.centers[0].y, 540 + 4 / s, 1e-6);
            // The next events of the burst add up from there (the view lags behind).
            map._wheel({ pixelDelta: Qt.point(10, 0), angleDelta: Qt.point(0, 0), x: 100, y: 100, accepted: false });
            tryVerify(() => bench.centers.length === 2, 200);
            fuzzyCompare(bench.centers[1].x, 960 - 20 / s, 1e-6);
            compare(map.shown.s, s, "frozen during the burst");
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
            compare(bench.zooms.length, 0);
        }

        function test_pinch_zooms_about_the_centroid() {
            map._pinch(1.2, Qt.point(100, 80));
            compare(bench.zooms.length, 1);
            fuzzyCompare(bench.zooms[0].f, 1.2, 1e-9);
            map._pinch(1.5, Qt.point(100, 80));
            map._pinch(1.5, Qt.point(100, 80));
            tryVerify(() => bench.zooms.length === 2, 200);
            fuzzyCompare(bench.zooms[1].f, 2.25, 1e-9, "accumulated within 33 ms");
            map._pinch(10, Qt.point(100, 80));
            wait(50);
            compare(bench.zooms[2].f, 4, "within toile's bounds");
        }

        function test_pin_click_goes_to_the_place() {
            const p = findChild(map, "minimapPin2");
            mouseClick(p, 7, 7);
            compare(bench.gotos.length, 1);
            compare(bench.gotos[0], 2);
            compare(bench.centers.length, 0, "not a map click");
        }

        function test_pin_drag_sends_only_at_the_release() {
            const p = findChild(map, "minimapPin2");
            const from = map.mapFromItem(p, 7, 7);
            mousePress(map, from.x, from.y);
            for (let i = 1; i <= 10; i++)
                mouseMove(map, from.x - 3 * i, from.y - 2 * i, 5);
            compare(bench.moves.length, 0, "nothing during the drag");
            compare(bench.centers.length, 0);
            verify(map.dragging);
            fuzzyCompare(p.x + 7, from.x - 30, 0.01, "the pin follows the pointer");
            mouseRelease(map, from.x - 30, from.y - 20);
            compare(bench.moves.length, 1);
            compare(bench.moves[0].n, 2);
            const want = Mini.toCanvas({ x: from.x - 30, y: from.y - 20 }, map.shown);
            fuzzyCompare(bench.moves[0].x, want.x, 1 / map.shown.s);
            fuzzyCompare(bench.moves[0].y, want.y, 1 / map.shown.s);
            compare(bench.gotos.length, 0);
            verify(!map.dragging);
            // Kept where dropped until toile's scene shows it ...
            map.placeMoveDone(true);
            fuzzyCompare(p.x + 7, from.x - 30, 0.01);
            // ... then the scene's position.
            map.scene = JSON.parse(JSON.stringify(bench.scene0));
            const p2 = findChild(map, "minimapPin2");
            fuzzyCompare(p2.x + 7, from.x, 0.01);
        }

        function test_pin_move_refused_goes_back() {
            const p = findChild(map, "minimapPin2");
            const from = map.mapFromItem(p, 7, 7);
            mousePress(map, from.x, from.y);
            mouseMove(map, from.x - 20, from.y, 5);
            mouseRelease(map, from.x - 20, from.y);
            compare(bench.moves.length, 1);
            map.placeMoveDone(false);
            fuzzyCompare(p.x + 7, from.x, 0.01);
        }

        function test_pin_drag_right_click_cancels() {
            const p = findChild(map, "minimapPin2");
            const from = map.mapFromItem(p, 7, 7);
            mousePress(map, from.x, from.y, Qt.LeftButton);
            mouseMove(map, from.x - 20, from.y - 10, 5);
            verify(map.dragging);
            mousePress(map, from.x - 20, from.y - 10, Qt.RightButton);
            mouseRelease(map, from.x - 20, from.y - 10, Qt.RightButton);
            mouseRelease(map, from.x - 20, from.y - 10, Qt.LeftButton);
            compare(bench.moves.length, 0);
            compare(bench.gotos.length, 0);
            compare(bench.centers.length, 0);
            fuzzyCompare(p.x + 7, from.x, 0.01, "back in place");
        }

        // Qt 6.12, right released first: the left release then comes as `canceled` (the grab is
        // gone). Left released first: it comes as a release, and the cancel flag must hold.
        function test_pin_drag_right_click_cancels_left_released_first() {
            const p = findChild(map, "minimapPin2");
            const from = map.mapFromItem(p, 7, 7);
            mousePress(map, from.x, from.y, Qt.LeftButton);
            mouseMove(map, from.x - 20, from.y - 10, 5);
            verify(map.dragging);
            mousePress(map, from.x - 20, from.y - 10, Qt.RightButton);
            mouseRelease(map, from.x - 20, from.y - 10, Qt.LeftButton);
            mouseRelease(map, from.x - 20, from.y - 10, Qt.RightButton);
            compare(bench.moves.length, 0);
            compare(bench.gotos.length, 0);
            compare(bench.centers.length, 0);
            verify(!map.dragging);
        }

        function test_pin_released_off_the_map_cancels() {
            const p = findChild(map, "minimapPin2");
            const from = map.mapFromItem(p, 7, 7);
            mousePress(map, from.x, from.y);
            mouseMove(map, from.x + 60, from.y + 60, 5);
            mouseMove(map, 300, 200, 5);    // past the map's bottom-right corner (288 x 180)
            mouseRelease(map, 300, 200);
            compare(bench.moves.length, 0);
            compare(bench.gotos.length, 0);
            fuzzyCompare(p.x + 7, from.x, 0.01);
        }

        // Judged by the pointer: a release just off the map's edge cancels, even though the pin's
        // centre (held 5 px left of the pointer) is still on the map.
        function test_pin_release_judged_by_the_pointer() {
            const p = findChild(map, "minimapPin2");
            const from = map.mapFromItem(p, 12, 7);
            mousePress(map, from.x, from.y);
            mouseMove(map, from.x + 10, from.y, 5);
            mouseMove(map, 290, from.y, 5);
            verify(p.x + 7 > 283 && p.x + 7 < 287, "pin centre still on the map: " + (p.x + 7));
            mouseRelease(map, 290, from.y);
            compare(bench.moves.length, 0);
            compare(bench.gotos.length, 0);
            // And just inside, it moves.
            const p2 = findChild(map, "minimapPin2");
            const from2 = map.mapFromItem(p2, 12, 7);
            mousePress(map, from2.x, from2.y);
            mouseMove(map, from2.x + 10, from2.y, 5);
            mouseMove(map, 287, from2.y, 5);
            mouseRelease(map, 287, from2.y);
            compare(bench.moves.length, 1);
        }

        function test_glide_target_keeps_toile_target_zoom() {
            // A zoom glide under way: the view is at 0.75, toile heads for 0.5 (scene read while moving).
            map.moving = true;
            map.view = { x: 0, y: 0, zoom: 0.75, w: 1920, h: 1080 };
            const sc = JSON.parse(JSON.stringify(bench.scene0));
            sc.target = { x: 0, y: 0, zoom: 0.5 };
            map.scene = sc;
            const c = mini({ x: 2500, y: 1500 });
            mouseClick(map, c.x, c.y);
            compare(map._glideTarget.zoom, 0.5);
            const target = findChild(map, "minimapTarget");
            verify(target.visible);
            const r = Mini.miniRect({ x: 0, y: 0, w: 3840, h: 2160 }, map.shown);
            fuzzyCompare(target.width, r.w, 0.01, "the size of a zoom-0.5 view");
            map.moving = false;
        }

        function test_right_click_alone_does_nothing() {
            const p = findChild(map, "minimapPin2");
            mouseClick(p, 7, 7, Qt.RightButton);
            const c = mini({ x: 2500, y: 1500 });
            mouseClick(map, c.x, c.y, Qt.RightButton);
            compare(bench.moves.length + bench.gotos.length + bench.centers.length + bench.zooms.length, 0);
        }

        function test_disabled_sends_nothing() {
            map.enabled = false;
            const c = mini({ x: 2500, y: 1500 });
            mouseClick(map, c.x, c.y);
            mouseWheel(map, c.x, c.y, 0, 120);
            mouseClick(findChild(map, "minimapPin2"), 7, 7);
            compare(bench.moves.length + bench.gotos.length + bench.centers.length + bench.zooms.length, 0);
        }

        function test_hover_and_nothing_at_rest() {
            mouseMove(map, 100, 100);
            tryCompare(map, "hovered", true, 500);
            mouseMove(bench, 5, 5);
            tryCompare(map, "hovered", false, 500);
            verify(!findChild(map, "minimapSendTimer").running);
            verify(!findChild(map, "minimapBurstTimer").running);
            verify(!map.dragging);
        }
    }
}
