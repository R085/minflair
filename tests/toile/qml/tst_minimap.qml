import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Toile"
import "../../../config/quickshell/Modules/Toile/minimap.js" as Mini

// Minimap (the content): what it draws for a scene, and which requests each input gives. A
// click centres (glide), a window click centres on the window, a drag anywhere moves the camera
// with the pointer (at most one command per 33 ms plus a last one at the release), the wheel zooms
// by 1.1 a notch, a vertical two-finger scroll zooms and no scroll pans, a pin click goes to the
// place, a pin drag sends nothing before the release and is cancelled by a right click or a
// release off the map; nothing runs at rest.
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
    property var forgets: []
    property var renames: []
    property var saves: []
    property int larges: 0
    property int pinToggles: 0
    property int dismisses: 0
    property int menus: 0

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
        onForgetRequested: (n) => bench.forgets.push(n)
        onRenameRequested: (n, text) => bench.renames.push({ n: n, text: text })
        onSaveRequested: (n, cx, cy) => bench.saves.push({ n: n, x: cx, y: cy })
        onLargeToggleRequested: bench.larges++
        onPinToggleRequested: bench.pinToggles++
        onDismissRequested: bench.dismisses++
        onMenuOpened: bench.menus++
    }

    property var shownLog: []
    property int camChanges: 0

    Component {
        id: freshMap

        Item {
            property alias map: inner

            Minimap {
                id: inner

                implicitWidth: 300
                implicitHeight: 200
                frameInset: 4
                animMs: 250
                scene: bench.scene0
                view: bench.view0
                onShownChanged: bench.shownLog.push(inner.shown.s)
                on_CamChanged: bench.camChanges++
            }
        }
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

        // Back to no animation, with every running fit animation over (they outlive animMs 0).
        function settleFast() {
            map.animMs = 0;
            map.view = bench.view0;
            map.moving = false;
            tryVerify(() => Math.abs(map.shown.s - map._fit.s) < 1e-9 && Math.abs(map.shown.ox - map._fit.ox) < 1e-9
                && Math.abs(map.shown.oy - map._fit.oy) < 1e-9 && Math.abs(map._camX - 0) < 1e-9, 1000, "settled");
        }

        function init() {
            map.enabled = true;
            map.moving = false;
            map.view = bench.view0;
            map.scene = bench.scene0;
            map.currentPlace = 2;
            map._pinOverride = null;     // a drop of an earlier test, never confirmed by a scene
            map._clearHeld();
            map.closeMenu();
            map.large = false;
            map.pinned = false;
            map.canSave = true;
            map.canForget = true;
            map.canRename = true;
            map.placeNames = [];
            map.lang = "fr";
            map.animMs = 0;
            bench.renames = [];
            bench.centers = [];
            bench.zooms = [];
            bench.gotos = [];
            bench.moves = [];
            bench.forgets = [];
            bench.saves = [];
            map.placesMask = -1;
            bench.larges = 0;
            bench.pinToggles = 0;
            bench.dismisses = 0;
            bench.menus = 0;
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

        // perf audit 8: a new scene changes the rows that differ; the windows and pins already
        // drawn stay (no delegate made again), moved, lit or dropped as the scene says.
        function test_a_new_scene_updates_in_place() {
            const w0 = findChild(map, "minimapWindow0");
            const w1 = findChild(map, "minimapWindow1");
            const p2 = findChild(map, "minimapPin2");
            verify(w0 && w1 && p2);
            map.scene = JSON.parse(JSON.stringify(bench.scene0));
            verify(findChild(map, "minimapWindow0") === w0, "same scene: same window item");
            verify(findChild(map, "minimapPin2") === p2, "same scene: same pin item");
            const sc = JSON.parse(JSON.stringify(bench.scene0));
            sc.windows[1].x = 3500;
            sc.windows[1].f = true;
            sc.places[0].x = 3200;
            map.scene = sc;
            verify(findChild(map, "minimapWindow1") === w1, "moved: the same item");
            verify(Qt.colorEqual(w1.border.color, map.accentColor), "now focused");
            const r = Mini.minRect(Mini.miniRect({ x: 3500, y: 0, w: 1000, h: 500 }, map.shown), Mini.WINDOW_MIN_W, Mini.WINDOW_MIN_H);
            fuzzyCompare(w1.x, r.x, 0.01);
            verify(findChild(map, "minimapPin2") === p2, "a place moved: the same pin");
            fuzzyCompare(p2.x + 7, mini({ x: 4160, y: 1540 }).x, 0.01);
            const one = JSON.parse(JSON.stringify(sc));
            one.windows = one.windows.slice(0, 1);
            map.scene = one;
            verify(findChild(map, "minimapWindow0") === w0, "the first stays");
            tryVerify(() => findChild(map, "minimapWindow1") === null, 1000, "the second is gone");
            map.scene = JSON.parse(JSON.stringify(bench.scene0));
            verify(findChild(map, "minimapWindow1") !== null, "back");
        }

        // r9: toile names each window by its address ("a"); a window's row is its own, whatever the
        // order of the scene (sorted by area): moved, never made again; a new window gets a new
        // row, a closed one loses its own.
        function scenes(windows) {
            const sc = JSON.parse(JSON.stringify(bench.scene0));
            sc.windows = windows;
            return sc;
        }
        readonly property var winA: ({ x: 0, y: 0, w: 1920, h: 1080, f: true, m: false, a: "0xa" })
        readonly property var winB: ({ x: 3000, y: 0, w: 1000, h: 500, f: false, m: true, a: "0xb" })

        function test_windows_keep_their_identity_by_address() {
            map.scene = scenes([winA, winB]);
            const wa = findChild(map, "minimapWindow0");
            const wb = findChild(map, "minimapWindow1");
            verify(wa && wb);
            compare(wa.wk, "0xa");
            compare(wb.wk, "0xb");
            // B grows past A: B first now. Each item stays its window's, its focus and look its own.
            const bigB = Object.assign({}, winB, { w: 3000, h: 2000 });
            map.scene = scenes([bigB, winA]);
            verify(findChild(map, "minimapWindow0") === wb, "B moved first: the same item");
            verify(findChild(map, "minimapWindow1") === wa, "A moved second: the same item");
            compare(wb.index, 0);
            verify(wa.wf && !wb.wf && wb.wm && !wa.wm);
            verify(Qt.colorEqual(wa.border.color, map.accentColor), "A keeps the keyboard's colour");
            fuzzyCompare(wb._box.w, 3000, 1e-9);
            // A window opens between them: a new item, the others kept.
            const c = { x: 500, y: 1500, w: 1500, h: 1000, f: false, m: false, a: "0xc" };
            map.scene = scenes([bigB, c, winA]);
            const wc = findChild(map, "minimapWindow1");
            verify(wc !== null && wc !== wa && wc !== wb && wc.wk === "0xc", "a new item for C");
            verify(findChild(map, "minimapWindow0") === wb && findChild(map, "minimapWindow2") === wa);
            // B closes: its item goes, A and C keep theirs.
            map.scene = scenes([c, winA]);
            verify(findChild(map, "minimapWindow0") === wc && findChild(map, "minimapWindow1") === wa);
            tryVerify(() => findChild(map, "minimapWindow2") === null, 1000, "B's item is gone");
            // A click on A still glides to A (the rows are in the scene's order).
            const pa = mini({ x: 960, y: 540 });
            mouseClick(map, pa.x, pa.y);
            compare(bench.centers.length, 1);
            fuzzyCompare(bench.centers[0].x, 960, 1e-6);
            fuzzyCompare(bench.centers[0].y, 540, 1e-6);
        }

        // r9: a window named by its address glides from its own last box to its new one, even
        // when the order changes in the same scene; once there, nothing runs.
        function test_a_window_glides_from_its_own_box() {
            map.scene = scenes([winA, winB]);
            map.animMs = 200;
            const wa = findChild(map, "minimapWindow0");
            const wb = findChild(map, "minimapWindow1");
            const movedA = Object.assign({}, winA, { x: 400 });
            const bigB = Object.assign({}, winB, { w: 3000, h: 2000 });
            map.scene = scenes([bigB, movedA]);
            verify(findChild(map, "minimapWindow1") === wa);
            verify(wa._box.x >= 0 && wa._box.x < 400, "A starts from its own box: " + JSON.stringify(wa._box));
            verify(wb._box.w >= 1000 && wb._box.w < 3000, "B starts from its own box: " + JSON.stringify(wb._box));
            tryVerify(() => wa._box.x > 1 && wa._box.x < 399, 1000, "A on its way");
            tryVerify(() => Mini.sameRect(wa._box, { x: 400, y: 0, w: 1920, h: 1080 }), 1000, "A there");
            tryVerify(() => Mini.sameRect(wb._box, { x: 3000, y: 0, w: 3000, h: 2000 }), 1000, "B there");
            compare(wa._t, 1);
            const r = Mini.minRect(Mini.miniRect(wa._box, map.shown), Mini.WINDOW_MIN_W, Mini.WINDOW_MIN_H);
            fuzzyCompare(wa.x, r.x, 0.01);
            // The same scene again: nothing starts.
            map.scene = scenes([bigB, movedA]);
            compare(wa._t, 1);
            settleFast();
        }

        // r9 review: a scene that arrives mid-glide turns the window from where it is drawn, never
        // from where it started nor from where it was going: no jump, then it arrives.
        function test_a_new_scene_mid_glide_does_not_jump() {
            map.scene = scenes([winA, winB]);
            map.animMs = 300;
            const wa = findChild(map, "minimapWindow0");
            map.scene = scenes([Object.assign({}, winA, { x: 1000 }), winB]);
            tryVerify(() => wa._box.x > 200 && wa._box.x < 800, 1000, "A mid-way");
            const at = wa._box.x;
            map.scene = scenes([Object.assign({}, winA, { x: -1000 }), winB]);
            // Drawn where it was (at most one frame of progress), then back the other way.
            verify(Math.abs(wa._box.x - at) < 100, "no jump: " + at + " -> " + wa._box.x);
            verify(wa._box.x > 0, "not back to its start nor at the new end: " + wa._box.x);
            tryVerify(() => wa._box.x < at - 1, 1000, "turned back");
            tryVerify(() => Mini.sameRect(wa._box, { x: -1000, y: 0, w: 1920, h: 1080 }), 1000, "there");
            compare(wa._t, 1);
            settleFast();
        }

        // Without addresses (a toile older than r9) the rows go by order: a row may change windows,
        // so it never glides, it is at once where its window is.
        function test_by_order_a_window_is_there_at_once() {
            map.animMs = 200;
            const w1 = findChild(map, "minimapWindow1");
            compare(w1.wk, "#1");
            const sc = JSON.parse(JSON.stringify(bench.scene0));
            sc.windows[1].x = 3500;
            map.scene = sc;
            verify(findChild(map, "minimapWindow1") === w1);
            fuzzyCompare(w1._box.x, 3500, 1e-9);
            compare(w1._t, 1);
            settleFast();
        }

        // Review fix round 1, Important 1: a view or scene that leaves the fit and the camera as they
        // are (a new object, the same numbers) starts no animation and redraws nothing.
        function test_an_unchanged_view_animates_nothing() {
            const o = createTemporaryObject(freshMap, bench);
            const m = o.map;
            wait(400);
            bench.shownLog = [];
            bench.camChanges = 0;
            m.view = JSON.parse(JSON.stringify(bench.view0));
            wait(400);
            compare(bench.shownLog.length, 0, "an identical view at rest: the fit is not redrawn");
            m.moving = true;
            m.view = JSON.parse(JSON.stringify(bench.view0));
            wait(400);      // the world of a moving camera, fitted once
            bench.shownLog = [];
            bench.camChanges = 0;
            for (let i = 0; i < 10; i++) {
                m.view = JSON.parse(JSON.stringify(bench.view0));
                m.scene = JSON.parse(JSON.stringify(bench.scene0));
                wait(33);
            }
            compare(bench.shownLog.length, 0, "identical views while moving: no identity animation");
            compare(bench.camChanges, 0, "the camera is not redrawn either");
            m.moving = false;
            wait(400);
            // A real change still glides.
            const s0 = m.shown.s;
            const far = JSON.parse(JSON.stringify(bench.scene0));
            far.windows.push({ x: 20000, y: 8000, w: 500, h: 500, f: false, m: false });
            m.scene = far;
            tryVerify(() => bench.shownLog.length > 2, 1000, "a new world glides");
            tryVerify(() => Math.abs(m.shown.s - m._fit.s) < 1e-9 && m.shown.s < s0, 1000, "to its fit");
        }

        // Review fix round 1, Important 2: a minimap is born at its fit, never gliding in from the
        // default scale 1 (the host makes a new one at each opening).
        function test_born_at_its_fit() {
            const o = createTemporaryObject(freshMap, bench);
            const m = o.map;
            const fit = m._fit.s;
            verify(fit < 0.5, "a world much larger than the map: " + fit);
            fuzzyCompare(m.shown.s, fit, 1e-9);
            bench.shownLog = [];
            wait(400);
            compare(bench.shownLog.length, 0, "nothing glides after creation: " + bench.shownLog.join(" "));
            fuzzyCompare(m.shown.s, fit, 1e-9);
            const cam = Mini.viewRect(bench.view0);
            fuzzyCompare(m._camW, cam.w, 1e-9);
        }

        function test_tiny_window_and_camera_keep_a_minimum() {
            map.scene = { serial: 2, view: bench.view0, target: { x: 0, y: 0, zoom: 1 }, current: 0, places: [],
                windows: [{ x: 0, y: 0, w: 1920, h: 1080, f: true, m: false }, { x: 1e6, y: 1e6, w: 1, h: 1, f: false, m: false }] };
            const cam = findChild(map, "minimapCamera");
            verify(cam.width >= 10 && cam.height >= 6, cam.width + "x" + cam.height);
            // The whole world fits: the window at 1e6 is on the map, at least 3 x 3.
            const tiny = findChild(map, "minimapWindow1");
            verify(tiny !== null && tiny.width >= 2.99 && tiny.width <= 3.01 && tiny.height >= 2.99 && tiny.height <= 3.01, "a 3 x 3 window");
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

        function scroll(dx, dy, inverted) {
            const ev = { pixelDelta: Qt.point(dx, dy), angleDelta: Qt.point(dx, dy), inverted: inverted === true, x: 100, y: 100, accepted: false };
            map._wheel(ev);
            return ev;
        }

        function test_two_finger_vertical_scroll_zooms_about_the_centre() {
            const ev = scroll(0, 20);
            verify(ev.accepted);
            compare(bench.zooms.length, 1);
            fuzzyCompare(bench.zooms[0].f, Math.exp(0.1), 1e-9, "as on toile's canvas: exp(0.005 px)");
            fuzzyCompare(bench.zooms[0].x, 960, 1e-6);
            fuzzyCompare(bench.zooms[0].y, 540, 1e-6);
            // Down: farther; the burst's steps add up within 33 ms.
            scroll(0, -10);
            scroll(0, -30);
            tryVerify(() => bench.zooms.length === 2, 200);
            fuzzyCompare(bench.zooms[1].f, Math.exp(-0.2), 1e-9);
            compare(bench.centers.length, 0, "no scroll moves the camera");
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
        }

        function test_scroll_follows_the_hand_with_natural_scrolling() {
            // Natural scrolling: fingers up arrive as a negative delta, `inverted` set.
            scroll(0, -20, true);
            compare(bench.zooms.length, 1);
            fuzzyCompare(bench.zooms[0].f, Math.exp(0.1), 1e-9, "fingers up: closer");
            wait(40);
            map._wheel({ pixelDelta: Qt.point(0, 0), angleDelta: Qt.point(0, -120), inverted: true, x: 1, y: 1, accepted: false });
            tryVerify(() => bench.zooms.length === 2, 200);
            fuzzyCompare(bench.zooms[1].f, 1.1, 1e-9, "wheel turned away: closer");
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
        }

        function test_horizontal_scroll_does_nothing() {
            const ev = scroll(30, 0);
            verify(ev.accepted, "taken, never passed under the map");
            scroll(-12, 0);
            wait(60);
            compare(bench.zooms.length + bench.centers.length, 0);
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
        }

        function test_the_map_keeps_fitting_during_a_zoom_burst() {
            const s0 = map.shown.s;
            scroll(0, -40);
            verify(findChild(map, "minimapBurstTimer").running);
            // toile zooms out: the view grows; the map fits it at once, the burst going on.
            map.moving = true;
            map.view = { x: -1920, y: -1080, zoom: 0.25, w: 1920, h: 1080 };
            verify(map.shown.s < s0, "not frozen by a zoom");
            const cam = findChild(map, "minimapCamera");
            verify(cam.x >= 0 && cam.y >= 0 && cam.x + cam.width <= 288.01 && cam.y + cam.height <= 180.01, "the camera stays on the map");
            map.moving = false;
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
        }

        function test_drag_anywhere_moves_the_camera_without_a_jump() {
            const cam = findChild(map, "minimapCamera");
            const c0 = cameraCentre();
            // Pressed on the empty map, away from the camera rectangle.
            const from = mini({ x: 2500, y: 1500 });
            verify(!Mini.inside({ x: cam.x, y: cam.y, w: cam.width, h: cam.height }, from));
            mousePress(map, from.x, from.y);
            mouseMove(map, from.x + 2, from.y, 0);
            compare(bench.centers.length, 0, "under the threshold: nothing");
            mouseMove(map, from.x + 6, from.y + 3, 0);
            compare(bench.centers.length, 1);
            fuzzyCompare(bench.centers[0].x, 960 + 6 / map.shown.s, 1e-6, "moved by the pointer's travel, no jump");
            fuzzyCompare(bench.centers[0].y, 540 + 3 / map.shown.s, 1e-6);
            verify(!bench.centers[0].glide);
            // The rectangle follows the pointer at once, before toile's view comes back.
            fuzzyCompare(cameraCentre().x, c0.x + 6, 0.01);
            fuzzyCompare(cameraCentre().y, c0.y + 3, 0.01);
            verify(map.dragging);
            mouseMove(map, from.x + 20, from.y + 10, 0);
            fuzzyCompare(cameraCentre().x, c0.x + 20, 0.01);
            mouseRelease(map, from.x + 20, from.y + 10);
            const last = bench.centers[bench.centers.length - 1];
            fuzzyCompare(last.x, 960 + 20 / map.shown.s, 1e-6);
            compare(bench.zooms.length, 0);
            // Still drawn there until toile's view shows it ...
            fuzzyCompare(cameraCentre().x, c0.x + 20, 0.01);
            map.moving = true;
            map.view = { x: last.x - 960, y: last.y - 540, zoom: 1, w: 1920, h: 1080 };
            compare(map._heldCentre, null, "toile's view is there: drawn from it again");
            fuzzyCompare(cameraCentre().x, c0.x + 20, 0.01);
            map.moving = false;
        }

        function test_drag_during_a_glide_starts_where_the_camera_is_then() {
            const c0 = cameraCentre();
            map.moving = true;
            mousePress(map, c0.x, c0.y);
            // toile glides on between the press and the drag's start.
            map.view = { x: 300, y: 100, zoom: 1, w: 1920, h: 1080 };
            mouseMove(map, c0.x + 6, c0.y, 0);
            compare(bench.centers.length, 1);
            fuzzyCompare(bench.centers[0].x, 1260 + 6 / map.shown.s, 1e-6, "from the glide's place, not back to the press's");
            fuzzyCompare(bench.centers[0].y, 640, 1e-6);
            mouseRelease(map, c0.x + 6, c0.y);
            map.moving = false;
        }

        function test_camera_and_windows_share_the_fit_while_moving() {
            // The camera rectangle is the view drawn through `shown`, like the windows: no lag of
            // its own behind them while the fit glides.
            map.animMs = 250;
            map.moving = true;
            const cam = findChild(map, "minimapCamera");
            const win0 = findChild(map, "minimapWindow0");
            map.view = { x: -6000, y: -3000, zoom: 0.5, w: 1920, h: 1080 };
            for (let i = 0; i < 6; i++) {
                wait(10);
                const r = Mini.miniRect({ x: map._camX, y: map._camY, w: map._camW, h: map._camH }, map.shown);
                fuzzyCompare(cam.x, r.x, 0.01, "same frame as the fit");
                const b = Mini.miniRect({ x: 0, y: 0, w: 1920, h: 1080 }, map.shown);
                fuzzyCompare(win0.x, b.x, 0.01);
            }
            settleFast();
        }

        // Released while toile reports a move (every drag command gives a moving `view`): the
        // rectangle stays where the drag put it when toile's view arrives, never a step back.
        function test_release_while_moving_hands_over_without_a_jump() {
            map.animMs = 250;
            map.moving = true;
            const c0 = cameraCentre();
            mousePress(map, c0.x, c0.y);
            mouseMove(map, c0.x + 6, c0.y, 0);
            fuzzyCompare(cameraCentre().x, c0.x + 6, 0.5, "the drag's first step at once, animations on");
            const first = bench.centers[bench.centers.length - 1];
            mouseMove(map, c0.x + 18, c0.y, 0);
            // toile's view of the first command comes in during the drag.
            map.view = { x: first.x - 960, y: first.y - 540, zoom: 1, w: 1920, h: 1080 };
            mouseMove(map, c0.x + 30, c0.y, 0);
            mouseRelease(map, c0.x + 30, c0.y);
            const last = bench.centers[bench.centers.length - 1];
            fuzzyCompare(cameraCentre().x, c0.x + 30, 0.5, "held at the release");
            // toile's last view: the rectangle hands over where it is.
            map.view = { x: last.x - 960, y: last.y - 540, zoom: 1, w: 1920, h: 1080 };
            compare(map._heldCentre, null);
            fuzzyCompare(cameraCentre().x, c0.x + 30, 0.5, "no step back when the view arrives");
            for (let i = 0; i < 5; i++) {
                wait(10);
                fuzzyCompare(cameraCentre().x, c0.x + 30, 0.5, "nor while it settles");
            }
            settleFast();
        }

        function test_released_drag_goes_back_to_toile_view_if_it_never_comes() {
            const c0 = cameraCentre();
            mousePress(map, c0.x, c0.y);
            mouseMove(map, c0.x + 10, c0.y, 0);
            mouseRelease(map, c0.x + 10, c0.y);
            fuzzyCompare(cameraCentre().x, c0.x + 10, 0.01);
            verify(findChild(map, "minimapSettleTimer").running);
            tryVerify(() => Math.abs(cameraCentre().x - c0.x) < 0.01, 1000, "back on toile's view");
            verify(!findChild(map, "minimapSettleTimer").running);
        }

        function test_zoom_while_dragging_keeps_the_dragged_centre() {
            const c0 = cameraCentre();
            mousePress(map, c0.x, c0.y);
            mouseMove(map, c0.x + 10, c0.y + 4, 0);
            mouseMove(map, c0.x + 12, c0.y + 4, 0);    // pending, within 33 ms
            mouseWheel(map, c0.x + 12, c0.y + 4, 0, 120);
            const want = { x: 960 + 12 / map.shown.s, y: 540 + 4 / map.shown.s };
            const lastCentre = bench.centers[bench.centers.length - 1];
            fuzzyCompare(lastCentre.x, want.x, 1e-6, "the pending centre goes first");
            tryVerify(() => bench.zooms.length === 1, 200, "the zoom 33 ms after it");
            fuzzyCompare(bench.zooms[0].x, want.x, 1e-6, "zoomed about the dragged centre, not toile's last view");
            fuzzyCompare(bench.zooms[0].y, want.y, 1e-6);
            verify(lastCentre.t <= bench.zooms[0].t);
            mouseRelease(map, c0.x + 12, c0.y + 4);
            tryVerify(() => !findChild(map, "minimapBurstTimer").running, 1000);
        }

        function test_camera_glides_between_toile_steps() {
            map.animMs = 250;
            map.moving = true;
            const cam = findChild(map, "minimapCamera");
            const x0 = cam.x;
            map.view = { x: 400, y: 0, zoom: 1, w: 1920, h: 1080 };
            verify(cam.x < x0 + 400 * map.shown.s - 0.5, "not at once: " + cam.x);
            tryVerify(() => Math.abs(cam.x - Mini.toMini({ x: 400, y: 0 }, map.shown).x) < 0.01, 300, "there within a step");
            settleFast();
        }

        // At rest after a move, the refit is the 250 ms OutCubic, not the 33 ms step of a move.
        function test_rest_refit_after_a_move_animates() {
            map.animMs = 250;
            const s0 = map.shown.s;
            map.moving = true;
            map.view = { x: -20000, y: -12000, zoom: 0.1, w: 1920, h: 1080 };    // the world grows
            tryVerify(() => Math.abs(map.shown.s - map._fit.s) < 1e-9, 500, "followed while moving");
            const sFar = map.shown.s;
            verify(sFar < s0 / 4);
            map.view = bench.view0;
            wait(80);
            map.moving = false;     // the rest: the world fits the content again
            verify(Math.abs(map._fit.s - s0) < 1e-9);
            // Sampled early and judged loosely: a 33 ms step is over long before; an OutCubic over
            // 250 ms is about 60 % there at 50 ms, still under 97 % at 170 ms (a loaded machine).
            wait(50);
            const mid = map.shown.s;
            verify(mid > sFar + 1e-6 && mid < s0 - 0.03 * (s0 - sFar), "still on its way: " + sFar + " < " + mid + " < " + s0);
            tryVerify(() => Math.abs(map.shown.s - s0) < 1e-9, 1000, "there at the end");
            settleFast();
        }

        function test_pointer_feedback() {
            const area = findChild(map, "minimapArea");
            compare(area.cursorShape, Qt.OpenHandCursor);
            // Over the focused window: lit; off every window: none.
            const win0 = findChild(map, "minimapWindow0");
            const win1 = findChild(map, "minimapWindow1");
            verify(!win0.lit && !win1.lit);
            const w = mini({ x: 300, y: 300 });
            mouseMove(map, w.x, w.y);
            tryCompare(map, "_hoverWin", 0, 500);
            verify(win0.lit && !win1.lit, "only the window under the pointer");
            verify(!Qt.colorEqual(win0.color, win0.base), "lit: tinted");
            verify(Qt.colorEqual(win0.border.color, map.accentColor), "the focused window keeps its accent border");
            const w1 = mini({ x: 3500, y: 250 });
            mouseMove(map, w1.x, w1.y);
            tryCompare(map, "_hoverWin", 1, 500);
            verify(win1.lit && !win0.lit);
            verify(!Qt.colorEqual(win1.color, win1.base), "lit: tinted");
            verify(!Qt.colorEqual(win1.border.color, map.borderColor), "lit: a brighter border");
            verify(Qt.colorEqual(win0.color, win0.base), "the other back to its colour");
            const off = mini({ x: 2500, y: 1500 });
            mouseMove(map, off.x, off.y);
            tryCompare(map, "_hoverWin", -1, 500);
            verify(!win0.lit && !win1.lit);
            verify(Qt.colorEqual(win1.border.color, map.borderColor));
            mousePress(map, off.x, off.y);
            compare(area.cursorShape, Qt.ClosedHandCursor);
            mouseRelease(map, off.x + 1, off.y);
            compare(area.cursorShape, Qt.OpenHandCursor);
            // A pin takes the hover: the window under it is not lit, the pin grows.
            const sc = JSON.parse(JSON.stringify(bench.scene0));
            sc.windows.push({ x: 3500, y: 1200, w: 1000, h: 800, f: false, m: false });
            map.scene = sc;
            const p = findChild(map, "minimapPin2");
            const at = map.mapFromItem(p, 7, 7);
            compare(Mini.hitWindow(sc.windows, map.shown, at), 2, "a window under the pin");
            const beside = mini({ x: 4400, y: 1900 });
            mouseMove(map, beside.x, beside.y);
            tryCompare(map, "_hoverWin", 2, 500);
            mouseMove(map, at.x, at.y);
            tryCompare(p, "look", 1.2, 500);
            compare(map._hoverWin, -1);
            mouseMove(bench, 5, 5);
            tryCompare(p, "look", 1, 500);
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

        function test_right_click_opens_a_menu_and_sends_nothing() {
            const p = findChild(map, "minimapPin2");
            mouseClick(p, 7, 7, Qt.RightButton);
            verify(map.menuOpen);
            compare(map._menu.kind, "place");
            compare(map._menu.n, 2);
            const menu = findChild(map, "minimapMenu");
            verify(menu.visible);
            compare(menu.title, "Espace 2");
            compare(findChild(map, "minimapMenuRow_goto").children[0].text, "Aller ici");
            compare(findChild(map, "minimapMenuRow_rename").children[0].text, "Renommer");
            compare(findChild(map, "minimapMenuRow_forget").children[0].text, "Supprimer l'espace");
            compare(findChild(map, "minimapMenuRow_forget").children[0].textFormat, Text.PlainText);
            const c = mini({ x: 500, y: 1500 });
            mouseClick(map, c.x, c.y, Qt.RightButton);
            compare(map._menu.kind, "map", "another right click: the map's menu there");
            compare(menu.title, "");
            compare(findChild(map, "minimapMenuRow_large").children[0].text, "Agrandir la carte");
            compare(findChild(map, "minimapMenuRow_pin").children[0].text, "Épingler la carte");
            map.large = true;
            map.pinned = true;
            compare(findChild(map, "minimapMenuRow_large").children[0].text, "Réduire la carte");
            compare(findChild(map, "minimapMenuRow_pin").children[0].text, "Détacher la carte");
            compare(bench.menus, 2);
            compare(bench.moves.length + bench.gotos.length + bench.centers.length + bench.zooms.length, 0);
        }

        // retours-7: a workspace is renamed from its pin's menu, in a short field of the menu.
        function test_rename_from_a_pin() {
            mouseClick(findChild(map, "minimapPin5"), 7, 7, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_rename"), 10, 10);
            verify(map.menuOpen, "the menu stays, as a field");
            verify(map.renaming);
            const input = findChild(map, "minimapMenuInput");
            verify(input.visible && input.activeFocus, "the field has the keyboard");
            compare(input.text, "");
            compare(findChild(map, "minimapMenu").placeholder, "Espace 5");
            keyClick(Qt.Key_M);
            keyClick(Qt.Key_A);
            keyClick(Qt.Key_F);
            compare(input.text, "maf", "F types, it does not enlarge the map");
            compare(bench.larges, 0);
            keyClick(Qt.Key_Return);
            compare(bench.renames, [{ n: 5, text: "maf" }]);
            verify(!map.menuOpen, "closed once sent");
            compare(bench.centers.length + bench.gotos.length, 0);
        }

        function test_rename_escape_cancels() {
            map.placeNames = ["", "Mails", "", "", "", "", "", "", ""];
            mouseClick(findChild(map, "minimapPin2"), 7, 7, Qt.RightButton);
            compare(findChild(map, "minimapMenu").title, "2 · Mails", "the name after the number");
            mouseClick(findChild(map, "minimapMenuRow_rename"), 10, 10);
            const input = findChild(map, "minimapMenuInput");
            compare(input.text, "Mails", "the current name, to edit");
            compare(input.selectedText, "Mails", "all selected: typing replaces it");
            keyClick(Qt.Key_X);
            keyClick(Qt.Key_Escape);
            verify(!map.menuOpen);
            compare(bench.renames, []);
            compare(bench.dismisses, 0, "Escape closed the field, not the map");
            // A press beside the field cancels too.
            mouseClick(findChild(map, "minimapPin2"), 7, 7, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_rename"), 10, 10);
            verify(map.renaming);
            const beside = mini({ x: 500, y: 1500 });
            mouseClick(map, beside.x, beside.y);
            verify(!map.menuOpen);
            compare(bench.renames, []);
        }

        // The field counts characters as toile does (code points), not UTF-16 units.
        function test_rename_limit_in_characters() {
            mouseClick(findChild(map, "minimapPin5"), 7, 7, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_rename"), 10, 10);
            const input = findChild(map, "minimapMenuInput");
            for (let i = 0; i < 40; i++)
                keyClick(Qt.Key_Z);
            compare(input.text.length, 32, "32 characters typed at most");
            keyClick(Qt.Key_Escape);
            const emoji = "😀".repeat(32);
            map.placeNames = ["", "", "", "", emoji, "", "", "", ""];
            mouseClick(findChild(map, "minimapPin5"), 7, 7, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_rename"), 10, 10);
            compare(input.text, emoji, "a name of 32 characters outside the BMP opens whole");
            keyClick(Qt.Key_Return);
            compare(bench.renames, [{ n: 5, text: emoji }]);
        }

        function test_rename_needs_a_newer_toile() {
            map.canRename = false;
            mouseClick(findChild(map, "minimapPin2"), 7, 7, Qt.RightButton);
            const row = findChild(map, "minimapMenuRow_rename");
            verify(row.off, "disabled");
            compare(findChild(row, "minimapMenuHint").text, "demande un toile plus récent");
            mouseClick(row, 10, 10);
            verify(!map.renaming);
        }

        function test_texts_in_english() {
            map.lang = "en";
            mouseClick(findChild(map, "minimapPin2"), 7, 7, Qt.RightButton);
            compare(findChild(map, "minimapMenu").title, "Workspace 2");
            compare(findChild(map, "minimapMenuRow_rename").children[0].text, "Rename");
            compare(findChild(map, "minimapMenuRow_forget").children[0].text, "Delete workspace");
            map.closeMenu();
            mouseClick(map, 150, 100, Qt.RightButton);
            compare(findChild(map, "minimapMenuRow_save").children[0].text, "Save a workspace here");
        }

        function test_pin_shows_its_name_on_hover() {
            map.placeNames = ["", "Mails", "", "", "", "", "", "", ""];
            const label = findChild(map, "minimapPinLabel2");
            verify(!label.visible);
            mouseMove(findChild(map, "minimapPin2"), 7, 7);
            tryVerify(() => label.visible, 500);
            compare(label.children[0].text, "2 · Mails");
            mouseMove(bench, 5, 5);
            tryVerify(() => !label.visible, 500);
            mouseMove(findChild(map, "minimapPin5"), 7, 7);
            tryVerify(() => findChild(map, "minimapPinLabel5").visible, 500);
            compare(findChild(map, "minimapPinLabel5").children[0].text, "Espace 5", "unnamed: its short name");
        }

        function test_menu_lies_inside_the_map() {
            mouseClick(map, 280, 175, Qt.RightButton);
            const menu = findChild(map, "minimapMenu");
            verify(menu.x >= 0 && menu.y >= 0 && menu.x + menu.width <= 288 && menu.y + menu.height <= 180,
                JSON.stringify([menu.x, menu.y, menu.width, menu.height]));
        }

        function test_menu_actions() {
            mouseClick(findChild(map, "minimapPin5"), 7, 7, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_forget"), 10, 10);
            compare(bench.forgets, [], "first a confirmation");
            verify(map.menuOpen);
            compare(findChild(map, "minimapMenuRow_forget").children[0].text, "Confirmer la suppression");
            mouseClick(findChild(map, "minimapMenuRow_forget"), 10, 10);
            compare(bench.forgets, [5]);
            verify(!map.menuOpen, "closed after its action");
            mouseClick(findChild(map, "minimapPin5"), 7, 7, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_goto"), 10, 10);
            compare(bench.gotos, [5]);
            mouseClick(map, 150, 100, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_large"), 10, 10);
            compare(bench.larges, 1);
            mouseClick(map, 150, 100, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_pin"), 10, 10);
            compare(bench.pinToggles, 1);
            compare(bench.centers.length, 0, "a click on a row is not a map click");
        }

        function test_a_press_beside_the_menu_only_closes_it() {
            mouseClick(map, 150, 100, Qt.RightButton);
            verify(map.menuOpen);
            const c = mini({ x: 2500, y: 1500 });
            mouseClick(map, c.x, c.y);
            verify(!map.menuOpen);
            compare(bench.centers.length, 0, "no glide");
            mouseClick(findChild(map, "minimapPin2"), 7, 7, Qt.RightButton);
            mouseClick(findChild(map, "minimapPin5"), 7, 7);
            verify(!map.menuOpen);
            compare(bench.gotos.length, 0, "no goto");
            // The next click is a click again.
            mouseClick(map, c.x, c.y);
            compare(bench.centers.length, 1);
        }

        function test_right_click_during_a_camera_drag_opens_no_menu() {
            const start = cameraCentre();
            mousePress(map, start.x, start.y);
            mouseMove(map, start.x + 20, start.y, 5);
            mousePress(map, start.x + 20, start.y, Qt.RightButton);
            mouseRelease(map, start.x + 20, start.y, Qt.RightButton);
            verify(!map.menuOpen);
            mouseRelease(map, start.x + 20, start.y);
            verify(bench.centers.length >= 1, "the drag went on");
        }

        function test_long_press_opens_the_menu() {
            const c = mini({ x: 2500, y: 1500 });
            mousePress(map, c.x, c.y);
            verify(findChild(map, "minimapLongPressTimer").running);
            wait(Mini.LONG_PRESS_MS + 100);
            verify(map.menuOpen);
            compare(map._menu.kind, "map");
            mouseMove(map, c.x + 30, c.y, 5);
            mouseRelease(map, c.x + 30, c.y);
            compare(bench.centers.length, 0, "the long press neither glides nor drags");
            verify(map.menuOpen, "still open after the release");
            map.closeMenu();
            // On a pin: its menu, no goto, no drag.
            const p = findChild(map, "minimapPin2");
            mousePress(p, 7, 7);
            wait(Mini.LONG_PRESS_MS + 100);
            verify(map.menuOpen);
            compare(map._menu.kind, "place");
            mouseRelease(p, 7, 7);
            compare(bench.gotos.length + bench.moves.length, 0);
            map.closeMenu();
            // A press that moves is a drag, never a long press.
            mousePress(map, c.x, c.y);
            mouseMove(map, c.x + 10, c.y, 5);
            verify(!findChild(map, "minimapLongPressTimer").running);
            wait(Mini.LONG_PRESS_MS + 100);
            verify(!map.menuOpen);
            mouseRelease(map, c.x + 10, c.y);
        }

        function test_keyboard() {
            map.forceActiveFocus();
            keyClick(Qt.Key_F);
            compare(bench.larges, 1, "F: enlarge / reduce");
            keyClick(Qt.Key_F, Qt.ShiftModifier);
            compare(bench.larges, 1, "Shift + F (a capital typed) does nothing");
            keyClick(Qt.Key_Escape);
            compare(bench.dismisses, 1, "Escape without a menu: dismiss");
            keyClick(Qt.Key_Menu);
            verify(map.menuOpen, "the Menu key: the map's menu");
            compare(map._menu.kind, "map");
            const cam = cameraCentre();
            fuzzyCompare(map._menu.x, cam.x, 0.01, "at the camera");
            const menu = findChild(map, "minimapMenu");
            verify(menu.activeFocus);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Down);
            compare(menu.current, 2);
            keyClick(Qt.Key_Return);
            compare(bench.pinToggles, 1, "the third row");
            verify(!map.menuOpen);
            verify(map.activeFocus, "the keyboard back to the map");
            keyClick(Qt.Key_F10, Qt.ShiftModifier);
            verify(map.menuOpen);
            keyClick(Qt.Key_Escape);
            verify(!map.menuOpen, "Escape closes the menu first");
            compare(bench.dismisses, 1);
            keyClick(Qt.Key_Escape);
            compare(bench.dismisses, 2);
        }

        function test_size_button_shows_while_hovered() {
            const b = findChild(map, "minimapSizeButton");
            verify(!b.shown);
            mouseMove(map, 150, 100);
            tryVerify(() => b.shown && b.visible, 1000);
            mouseClick(findChild(map, "minimapSizeArea"), 11, 11);
            compare(bench.larges, 1);
            compare(bench.centers.length, 0, "not a map click");
        }

        function test_a_forgotten_place_closes_its_menu() {
            mouseClick(findChild(map, "minimapPin5"), 7, 7, Qt.RightButton);
            verify(map.menuOpen);
            const sc = JSON.parse(JSON.stringify(bench.scene0));
            sc.places = [sc.places[0]];
            map.scene = sc;
            verify(!map.menuOpen);
        }

        function test_grid_follows_the_fit() {
            const lv = map._gridLevel;
            const spacing = lv.step * map.shown.s;
            verify(spacing >= 24 && spacing < 48, String(spacing));
            verify(map._gridXCount >= 288 / 48 - 1 && map._gridYCount >= 180 / 48 - 1);
            // Each line at its canvas multiple, through the fit drawn now.
            for (let i = 0; i < map._gridXCount; i++) {
                const line = findChild(map, "minimapGridV" + i);
                const m = map._gridX.first + i;
                compare(line.x, Math.round(Mini.toMini({ x: m * lv.step, y: 0 }, map.shown).x));
                compare(line.opacity, m % 2 === 0 ? 1 : lv.fade);
                verify(Qt.colorEqual(line.color, map.gridColor));
            }
            // A larger world (a far window): a coarser scale, the lines follow.
            const sc = JSON.parse(JSON.stringify(bench.scene0));
            sc.windows.push({ x: 60000, y: 30000, w: 1000, h: 800, f: false, m: false });
            map.scene = sc;
            const lv2 = map._gridLevel;
            verify(lv2.step > lv.step, lv2.step + " > " + lv.step);
            const h0 = findChild(map, "minimapGridH0");
            compare(h0.y, Math.round(Mini.toMini({ x: 0, y: map._gridY.first * lv2.step }, map.shown).y));
        }

        function test_forget_confirmed_from_the_keyboard() {
            mouseClick(findChild(map, "minimapPin2"), 7, 7, Qt.RightButton);
            const menu = findChild(map, "minimapMenu");
            verify(menu.activeFocus);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Down);
            keyClick(Qt.Key_Down);
            compare(menu.current, 2);
            keyClick(Qt.Key_Return);
            compare(bench.forgets, []);
            compare(menu.current, 2, "the light stays on the row to confirm");
            keyClick(Qt.Key_Return);
            compare(bench.forgets, [2]);
            // A menu opened again asks again.
            mouseClick(findChild(map, "minimapPin2"), 7, 7, Qt.RightButton);
            compare(findChild(map, "minimapMenuRow_forget").children[0].text, "Supprimer l'espace");
        }

        function test_grid_lines_stop_at_the_panel_corners() {
            map.frameInset = 8;
            map.panelRadius = 16;
            for (let i = 0; i < map._gridXCount; i++) {
                const line = findChild(map, "minimapGridV" + i);
                const d = Math.min(line.x - 8, 288 - line.x - 1);
                fuzzyCompare(line.y, 8 + Mini.gridInset(d, 16), 1e-6);
                fuzzyCompare(line.y + line.height, 180 - Mini.gridInset(d, 16), 1e-6);
            }
            for (let j = 0; j < map._gridYCount; j++) {
                const h = findChild(map, "minimapGridH" + j);
                const d = Math.min(h.y - 8, 180 - h.y - 1);
                fuzzyCompare(h.x, 8 + Mini.gridInset(d, 16), 1e-6);
            }
            map.frameInset = 0;
            map.panelRadius = 0;
        }

        function test_save_a_place_here() {
            const c = mini({ x: 1000, y: 700 });
            mouseClick(map, c.x, c.y, Qt.RightButton);
            const row = findChild(map, "minimapMenuRow_save");
            compare(row.children[0].text, "Enregistrer un espace ici");
            compare(row.children[0].textFormat, Text.PlainText);
            mouseClick(row, 10, 10);
            compare(bench.saves.length, 1);
            compare(bench.saves[0].n, 1, "the lowest free number (2 and 5 are saved)");
            const want = Mini.toCanvas(c, map.shown);
            fuzzyCompare(bench.saves[0].x, want.x, 1 / map.shown.s);
            fuzzyCompare(bench.saves[0].y, want.y, 1 / map.shown.s);
            verify(!map.menuOpen);
            compare(bench.centers.length, 0, "no camera move");
            // The service's mask, fresher than the scene, decides.
            map.placesMask = 0b000011111;
            mouseClick(map, c.x, c.y, Qt.RightButton);
            mouseClick(findChild(map, "minimapMenuRow_save"), 10, 10);
            compare(bench.saves[1].n, 6);
        }

        function test_save_disabled_when_nine_places_are_saved() {
            map.placesMask = 0x1ff;
            mouseClick(map, 150, 100, Qt.RightButton);
            const row = findChild(map, "minimapMenuRow_save");
            verify(row.off);
            compare(findChild(row, "minimapMenuHint").text, "9 espaces déjà pris");
            mouseClick(row, 10, 10);
            compare(bench.saves.length, 0, "a click does nothing");
            verify(map.menuOpen, "and keeps the menu");
            // The keyboard skips it.
            const menu = findChild(map, "minimapMenu");
            keyClick(Qt.Key_Down);
            compare(menu.current, 1, "the first usable row");
            keyClick(Qt.Key_Up);
            compare(menu.current, 2, "wrapping past the disabled one");
            menu.current = 0;
            keyClick(Qt.Key_Return);
            compare(bench.saves.length, 0);
            // A place forgotten: available again.
            map.placesMask = 0x1ff & ~(1 << 6);
            const again = findChild(map, "minimapMenuRow_save");
            verify(!again.off);
            mouseClick(again, 10, 10);
            compare(bench.saves[0].n, 7);
        }

        // retours-5 patch: a toile too old to save or forget a place: the entries stay, disabled,
        // and say why; nothing is asked of toile.
        function test_older_toile_save_and_forget_disabled() {
            map.canSave = false;
            map.canForget = false;
            mouseClick(map, 150, 100, Qt.RightButton);
            compare(map.menuKind, "map");
            const save = findChild(map, "minimapMenuRow_save");
            verify(save.off);
            compare(findChild(save, "minimapMenuHint").text, "demande un toile plus récent");
            mouseClick(save, 10, 10);
            compare(bench.saves.length, 0, "nothing saved");
            verify(map.menuOpen, "the menu stays");
            map.closeMenu();
            mouseClick(findChild(map, "minimapPin5"), 7, 7, Qt.RightButton);
            compare(map.menuKind, "place", "a pin's menu: its host asks for forget, not save");
            const forget = findChild(map, "minimapMenuRow_forget");
            verify(forget.off);
            compare(forget.children[0].text, "Supprimer l'espace");
            compare(findChild(forget, "minimapMenuHint").text, "demande un toile plus récent");
            mouseClick(forget, 10, 10);
            mouseClick(forget, 10, 10);
            compare(bench.forgets, [], "nothing forgotten, no confirmation");
            // Go to the place still works.
            mouseClick(findChild(map, "minimapMenuRow_goto"), 10, 10);
            compare(bench.gotos, [5]);
            // A newer toile (a new session): available again.
            map.canSave = true;
            mouseClick(map, 150, 100, Qt.RightButton);
            verify(!findChild(map, "minimapMenuRow_save").off);
            map.closeMenu();
            compare(map.menuKind, "");
        }

        function test_disabled_closes_the_menu() {
            mouseClick(map, 150, 100, Qt.RightButton);
            verify(map.menuOpen);
            map.enabled = false;
            verify(!map.menuOpen);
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
