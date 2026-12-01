import QtQuick
import QtTest
import qs.Core
import qs.Core.Services
import "../../../config/quickshell/Modules/Switcher"

// retours-4 L1: the Alt + Tab switcher, its logic (SwitcherCore) and its face (SwitcherPanel) wired
// as Switcher.qml wires them, against the fake ToileService: the list in MRU order with the next
// window preselected, Tab / SHIFT + Tab / arrows while ALT is held, ALT's release shows the
// selection (toile's `show`), Escape cancels, a click shows the window clicked; without toile,
// Hyprland's clients; a window toile refuses is focused by Hyprland.
Item {
    id: scene

    width: 1280
    height: 800

    readonly property var four: [
        { address: "0xa1", cls: "kitty", title: "shell", canvas: true, place: 0 },
        { address: "0xb2", cls: "firefox", title: "web", canvas: true, place: 2 },
        { address: "0xc3", cls: "code", title: "editor", canvas: false, place: 0 },
        { address: "0xd4", cls: "mpv", title: "video", canvas: true, place: 5 }
    ]
    property var fallbacks: []
    property int clientAsks: 0
    property int lastSeq: 0

    SwitcherCore {
        id: core

        onWantsClients: (seq) => {
            scene.clientAsks++;
            scene.lastSeq = seq;
        }
        onFocusFallback: (address) => {
            scene.fallbacks = scene.fallbacks.concat([address]);
        }
    }

    Loader {
        id: face

        anchors.fill: parent
        active: core.active

        sourceComponent: SwitcherPanel {
            windows: core.windows
            index: core.index
            shown: core.shown
            loading: core.loading
            onMove: (dir) => {
                return core.move(dir);
            }
            onReleased: core.release()
            onCommit: core.commit()
            onCancel: core.cancel()
            onChoose: (i) => {
                return core.choose(i);
            }
        }
    }

    TestCase {
        name: "Switcher"
        when: windowShown

        function shows() {
            return ToileService.calls.filter((c) => c.verb === "show").map((c) => c.address);
        }

        function openWithKeyboard() {
            core.next();
            verify(core.active, "open");
            tryVerify(() => face.item !== null);
            face.item.forceActiveFocus();
            waitForRendering(face.item);
        }

        function init() {
            core.cancel();
            Constants.durationFactor = 0;
            ToileService.available = true;
            ToileService.answer = true;
            ToileService.holdWindows = false;
            ToileService.windowsList = scene.four;
            ToileService.calls = [];
            ToileService.features = ["forget", "fullscreen", "save", "presses", "overview_pick", "settings", "binds", "windows", "show"];
            ToileService.outdated = 0;
            ToileService.needed = [];
            scene.fallbacks = [];
            scene.clientAsks = 0;
        }

        function cleanupTestCase() {
            Constants.durationFactor = 1;
        }

        function test_opens_on_the_next_window() {
            openWithKeyboard();
            verify(core.shown);
            compare(core.windows.length, 4);
            compare(core.index, 1, "the window used before the current one");
            compare(ToileService.calls.filter((c) => c.verb === "windows").length, 1);
            verify(findChild(face.item, "switcherRow3") !== null, "a row per window");
        }

        function test_tab_shift_tab_arrows_then_release() {
            openWithKeyboard();
            // ALT stays held: QtTest's modifier arguments would press and release it around each
            // key, and its release shows the selection.
            keyClick(Qt.Key_Tab);
            compare(core.index, 2);
            keyClick(Qt.Key_Backtab);
            compare(core.index, 1);
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Down);
            compare(core.index, 3);
            keyClick(Qt.Key_Right);
            compare(core.index, 0, "wraps");
            keyClick(Qt.Key_Up);
            compare(core.index, 3);
            keyRelease(Qt.Key_Alt);
            compare(core.active, false, "closed on ALT's release");
            compare(shows(), ["0xd4"]);
            compare(face.item, null, "the window (and the keyboard) is gone");
        }

        function test_socket_moves_while_open() {
            openWithKeyboard();
            core.next();                    // ALT + Tab again: Hyprland's bind, the socket
            compare(core.index, 2);
            core.prev();
            compare(core.index, 1);
            keyPress(Qt.Key_Shift);
            verify(face.item.shiftHeld, "SHIFT followed for ALT + SHIFT + Tab on the plain socket");
            keyRelease(Qt.Key_Shift);
            verify(!face.item.shiftHeld);
        }

        function test_escape_cancels() {
            openWithKeyboard();
            keyClick(Qt.Key_Escape);
            compare(core.active, false);
            compare(shows(), []);
        }

        function test_return_shows() {
            openWithKeyboard();
            keyClick(Qt.Key_Return);
            compare(shows(), ["0xb2"]);
        }

        function test_click_shows_that_window() {
            openWithKeyboard();
            const row = findChild(face.item, "switcherRow2");
            mouseClick(row);
            compare(core.active, false);
            compare(shows(), ["0xc3"]);
        }

        function test_click_beside_the_card_cancels() {
            openWithKeyboard();
            mouseClick(face.item, 10, 10);
            compare(core.active, false);
            compare(shows(), []);
        }

        function test_release_before_the_list() {
            ToileService.holdWindows = true;
            core.next();
            verify(core.active);
            verify(core.shown && core.loading, "a placeholder card at once");
            tryVerify(() => face.item !== null);
            const ph = findChild(face.item, "switcherPlaceholder");
            verify(ph && ph.visible, "the placeholder row");
            compare(ph.text, "Recherche des fenêtres…");
            core.release();                 // ALT's release, or toile's `commit` line
            compare(core.active, true, "waits for the list");
            compare(shows(), []);
            ToileService.replyWindows();
            compare(shows(), ["0xb2"], "shown once the list came");
            compare(core.active, false);
        }

        function test_a_slow_toile_falls_back_to_hyprlands_clients() {
            ToileService.holdWindows = true;
            core.next();
            compare(scene.clientAsks, 0);
            tryCompare(scene, "clientAsks", 1, 2000);     // after core.toileWaitMs
            core.clientsListed(scene.lastSeq, JSON.stringify([
                { address: "0x20", class: "b", title: "current", focusHistoryID: 0 },
                { address: "0x10", class: "a", title: "older", focusHistoryID: 1 }
            ]));
            verify(!core.loading);
            compare(core.windows[1].address, "0x10");
            ToileService.replyWindows();                   // toile, late: the first list stays
            compare(core.windows.length, 2);
            core.cancel();
        }

        function test_no_fallback_after_escape() {
            ToileService.holdWindows = true;
            core.next();
            core.cancel();
            wait(core.toileWaitMs + 100);
            compare(scene.clientAsks, 0);
            ToileService.replyWindows();
            compare(core.active, false);
        }

        function test_empty_list_says_so() {
            ToileService.windowsList = [];
            openWithKeyboard();
            const ph = findChild(face.item, "switcherPlaceholder");
            verify(ph.visible);
            compare(ph.text, "Aucune fenêtre");
            keyClick(Qt.Key_Escape);
        }

        function test_quick_tap_whose_release_came_first() {
            core.release();                 // ..._switcher_commit read before ..._switcher
            core.next();
            compare(core.active, false, "nothing drawn");
            compare(shows(), ["0xb2"]);
        }

        function test_without_toile_hyprlands_clients() {
            ToileService.available = false;
            core.next();
            compare(scene.clientAsks, 1);
            core.clientsListed(scene.lastSeq, JSON.stringify([
                { address: "0x10", class: "a", title: "older", focusHistoryID: 1 },
                { address: "0x20", class: "b", title: "current", focusHistoryID: 0 }
            ]));
            verify(core.shown);
            compare(core.windows[0].address, "0x20");
            compare(core.index, 1);
            core.release();
            compare(scene.fallbacks, ["0x10"], "focused by Hyprland");
        }

        // retours-5 patch: a toile older than this HUD (its hello names neither `windows` nor
        // `show`): Hyprland's clients and Hyprland's focus at once, nothing asked of toile, and the
        // capsule's "toile n'est pas à jour" asked for.
        function test_older_toile_hyprland_does_it() {
            ToileService.features = ["forget", "save"];
            core.next();
            compare(scene.clientAsks, 1, "Hyprland's clients at once");
            core.clientsListed(scene.lastSeq, JSON.stringify([
                { address: "0x10", class: "a", title: "older", focusHistoryID: 1 },
                { address: "0x20", class: "b", title: "current", focusHistoryID: 0 }
            ]));
            verify(core.shown);
            core.release();
            compare(scene.fallbacks, ["0x10"], "focused by Hyprland");
            compare(ToileService.calls.filter((c) => c.verb === "windows" || c.verb === "show").length, 0, "nothing asked of toile");
            compare(ToileService.outdated, 1, "told");
            verify(ToileService.needed.indexOf("show") >= 0);
        }

        // `windows` there, `show` not: toile's list, Hyprland's focus.
        function test_toile_without_show() {
            ToileService.features = ["windows"];
            openWithKeyboard();
            keyRelease(Qt.Key_Alt);
            compare(shows(), [], "no show sent");
            compare(scene.fallbacks, ["0xb2"], "focused by Hyprland");
            compare(ToileService.outdated, 1, "told");
        }

        function test_current_toile_says_nothing() {
            openWithKeyboard();
            keyRelease(Qt.Key_Alt);
            compare(shows(), ["0xb2"]);
            compare(ToileService.outdated, 0);
        }

        function test_toile_refuses_the_window() {
            ToileService.answer = false;
            openWithKeyboard();
            keyRelease(Qt.Key_Alt);
            compare(shows(), ["0xb2"]);
            compare(scene.fallbacks, ["0xb2"], "then focused by Hyprland");
        }

        function test_appears_with_a_morph() {
            Constants.durationFactor = 10;      // slow, to see it midway
            core.next();
            tryVerify(() => face.item !== null);
            verify(face.item.appear < 1, "grows in");
            tryCompare(face.item, "appear", 1, 5000);
            core.cancel();
        }
    }
}
