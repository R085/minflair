import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Bar/Styles/Convex"

// G2, fix round 1: the convex frame leaves for a real fullscreen window at toile's
// `toile>>fullscreen,<1|0>,<ms>` (a canvas window), for the window's own time, on OutCubic; any
// other window, and a session without toile, through Hyprland's path for the fallback time.
// `fakeToile` stands in for ToileService (its `fullscreen` / `fullscreenMs`, set in the same order:
// the time first), `hypr` for Hyprland's event and mode query.
Item {
    id: scene

    width: 400
    height: 300

    QtObject {
        id: fakeToile

        property bool available: true
        property bool fullscreen: false
        property int fullscreenMs: 0

        // As ToileService._setState: the transition's time, then the state.
        function post(on, ms) {
            fullscreenMs = ms;
            fullscreen = on;
        }

        // `ready,0` (toile unloaded) or the event socket lost: the claim goes, at once.
        function drop() {
            fullscreenMs = 0;
            fullscreen = false;
        }
    }

    QtObject {
        id: hypr

        property bool fullscreen: false
    }

    ConvexFullscreenMotion {
        id: motion

        toileHere: fakeToile.available
        toileFullscreen: fakeToile.fullscreen
        toileMs: fakeToile.fullscreenMs
        hyprFullscreen: hypr.fullscreen
        animationsOn: true
        fallbackMs: 400
    }

    TestCase {
        name: "FullscreenMotion"
        when: windowShown

        function init() {
            motion.animationsOn = false;
            fakeToile.available = true;
            fakeToile.drop();
            hypr.fullscreen = false;
            motion.animationsOn = true;
            compare(motion.hidden, false);
            compare(motion.progress, 1);
            compare(motion.running, false);
        }

        function test_canvas_window_leaves_on_toile_s_event_for_its_time() {
            fakeToile.post(true, 4000);
            // The same call: no process, no frame of delay.
            compare(motion.hidden, true);
            verify(motion.running);
            compare(motion.lastMs, 4000);
            compare(motion.easingType, Easing.OutCubic, "the window's curve");
            wait(300);
            verify(motion.progress > 0 && motion.progress < 1, "under way: " + motion.progress);
            tryCompare(motion, "progress", 0, 6000);
            tryCompare(motion, "running", false, 500);
            // Hyprland's query confirms later: nothing moves again.
            hypr.fullscreen = true;
            compare(motion.running, false);
            compare(motion.progress, 0);
        }

        function test_way_back_is_toile_s_time_in_either_order() {
            for (const toileFirst of [true, false]) {
                fakeToile.post(true, 0);
                hypr.fullscreen = true;
                compare(motion.progress, 0);
                if (toileFirst) {
                    fakeToile.post(false, 250);
                    compare(motion.hidden, true, "Hyprland's path still says fullscreen");
                    hypr.fullscreen = false;
                } else {
                    hypr.fullscreen = false;
                    compare(motion.hidden, true, "toile still says fullscreen");
                    fakeToile.post(false, 250);
                }
                compare(motion.hidden, false);
                compare(motion.lastMs, 250, "the window's time, toile first: " + toileFirst);
                tryCompare(motion, "progress", 1, 2000);
            }
        }

        function test_zero_ms_is_instant() {
            fakeToile.post(true, 0);
            compare(motion.progress, 0);
            compare(motion.running, false);
            fakeToile.post(false, 0);
            compare(motion.progress, 1);
        }

        function test_other_window_takes_hyprland_s_path() {
            hypr.fullscreen = true;
            compare(motion.hidden, true);
            compare(motion.lastMs, 400, "the fallback time");
            tryCompare(motion, "progress", 0, 2000);
            hypr.fullscreen = false;
            compare(motion.hidden, false);
            tryCompare(motion, "progress", 1, 2000);
        }

        function test_without_toile_on_this_screen() {
            fakeToile.available = false;
            fakeToile.post(true, 300);
            compare(motion.hidden, false, "another screen's canvas window is not ours");
            hypr.fullscreen = true;
            compare(motion.lastMs, 400);
            tryCompare(motion, "progress", 0, 2000);
        }

        function test_toile_unloaded_never_leaves_the_frame_away() {
            // `ready,0` (no `fullscreen,0` after it) or the socket lost: ToileService clears its
            // claim (toile_proto applyEvent / clearFullscreen); the frame comes back at once.
            fakeToile.post(true, 300);
            tryCompare(motion, "progress", 0, 2000);
            fakeToile.drop();
            compare(motion.hidden, false);
            compare(motion.progress, 1, "back at once");
        }

        function test_turn_mid_course_starts_from_where_it_is() {
            fakeToile.post(true, 2000);
            wait(200);
            const mid = motion.progress;
            verify(mid > 0 && mid < 1);
            fakeToile.post(false, 2000);
            verify(Math.abs(motion.progress - mid) < 0.05, "no jump at the turn: " + mid + " -> " + motion.progress);
            tryCompare(motion, "progress", 1, 4000);
        }

        function test_animations_off_lands_at_once() {
            fakeToile.post(true, 2000);
            wait(100);
            verify(motion.running);
            motion.animationsOn = false;
            compare(motion.running, false);
            compare(motion.progress, 0);
            fakeToile.post(false, 2000);
            compare(motion.progress, 1, "instant while off");
        }
    }
}
