import QtQuick
import QtTest
import qs.Core.Services
import qs.Testing

// The real NotificationProgressBar on the real NotificationData (retours-7 X1): the continuous bar
// by default, the dashes as a setting (SettingsService.notifProgressStyle). The bar's end moves
// only when it crosses a device pixel (a timer per pixel, no animation at the screen's rate), and
// nothing ticks while the count is paused.
Item {
    id: scene

    width: 400
    height: 100

    Component {
        id: ndComponent

        NotificationData {
        }
    }

    Component {
        id: barComponent

        NotificationProgressBar {
            width: 300
        }
    }

    TestCase {
        name: "NotificationProgress"
        when: windowShown

        function make(style) {
            SettingsService.notifProgressStyle = style;
            const nd = createTemporaryObject(ndComponent, scene, { summary: "Bench", popup: true });
            verify(nd !== null);
            const bar = createTemporaryObject(barComponent, scene, { notifData: nd });
            verify(bar !== null);
            nd.startProgress();
            return { nd: nd, bar: bar };
        }

        function fill(bar) {
            return findChild(bar, "notifProgressFill");
        }

        function cleanup() {
            SettingsService.notifProgressStyle = "bar";
        }

        function test_bar_by_default() {
            SettingsService.notifProgressStyle = "bar";
            const o = make("bar");
            verify(!o.bar.dashes);
            verify(findChild(o.bar, "notifProgressBar").visible, "the bar shows");
            compare(fill(o.bar).width, 300, "full at the start");
            verify(o.bar.running);
        }

        function test_bar_moves_by_the_pixel() {
            const o = make("bar");
            let changes = 0;
            const spy = function() { changes++; };
            o.bar.shownChanged.connect(spy);
            wait(500);
            o.bar.shownChanged.disconnect(spy);
            const w = fill(o.bar).width;
            const moved = 300 - w;
            // 300 px in 5 s: it follows the time really spent (a loaded machine waits longer),
            // one change per pixel crossed, never more.
            const expected = 300 * (1 - o.nd.timeLeft());
            verify(moved >= 10, "it moved: " + moved + " px");
            verify(Math.abs(moved - expected) <= 3, "moved " + moved + " px, the time says " + expected);
            verify(changes >= moved / 2, "it follows the time: " + changes + " changes for " + moved + " px");
            verify(changes <= moved + 2, changes + " changes for " + moved + " px: one per pixel at most");
            fuzzyCompare(w, Math.round(w), 1e-6, "a whole pixel");
            fuzzyCompare(o.bar.shown, o.nd.timeLeft(), 0.02);
        }

        function test_paused_bar_stands_still() {
            const o = make("bar");
            wait(300);
            o.nd.lock("hover");
            verify(!o.bar.running, "no timer while paused");
            const w = fill(o.bar).width;
            fuzzyCompare(w / 300, o.nd.timeLeft(), 1 / 300 + 1e-6, "where the pause left it");
            let changes = 0;
            const spy = function() { changes++; };
            o.bar.shownChanged.connect(spy);
            wait(300);
            o.bar.shownChanged.disconnect(spy);
            compare(changes, 0, "nothing moves while paused");
            o.nd.unlock("hover");
            verify(o.bar.running, "resumed");
            tryVerify(() => fill(o.bar).width < w, 500, "it shortens again");
        }

        function test_bar_empties_at_the_end() {
            SettingsService.notifProgressStyle = "bar";
            const nd = createTemporaryObject(ndComponent, scene, { summary: "Volume", popup: true });
            const bar = createTemporaryObject(barComponent, scene, { notifData: nd });
            nd.startProgress();
            // Volume's bubble has no bar shown (and so no timer), and its count still ends.
            verify(!bar.visible);
            verify(!bar.running);
            tryVerify(() => !nd.counting, 2500);
            compare(bar.shown, 0);
        }

        function test_dashes_as_a_setting() {
            const o = make("dashes");
            verify(o.bar.dashes);
            verify(!o.bar.running, "no pixel timer for the dashes");
            verify(!findChild(o.bar, "notifProgressBar").visible, "no bar");
            compare(o.bar.steps, 5);
            compare(o.bar.lit, 5);
            tryVerify(() => o.bar.lit === 4, 1500, "a dash goes out after about a second");
        }

        function test_switch_style_live() {
            const o = make("bar");
            wait(200);
            SettingsService.notifProgressStyle = "dashes";
            verify(!o.bar.running);
            SettingsService.notifProgressStyle = "bar";
            verify(o.bar.running);
            fuzzyCompare(o.bar.shown, o.nd.timeLeft(), 0.01);
        }
    }
}
