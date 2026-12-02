import QtQuick
import QtTest
import Quickshell.Io
import qs.Core.Services
import "../../../config/quickshell/Core/Components"

// The split HUD's layers (HudLayerState, the logic of HudLayer.qml; HudFocus; HudOrderCheck): the
// size asked grows at once and shrinks only at rest, the layer draws only at the size it asked for,
// its input region is in its own pixels; one layer at most has the keyboard, and the one that loses
// it drops its focused field; the order check at load, its notice in toile's session only.
// HudFocus is the real singleton (tests/toile/qml_stubs/qs/Core/Services/qmldir points at it).
Item {
    id: scene

    width: 800
    height: 600

    HudLayerState {
        id: left

        edge: "left"
        screenSize: ({ "w": 1920, "h": 1080 })
        focusKey: "menu"
        focusRoot: leftRoot
    }

    HudLayerState {
        id: right

        edge: "right"
        screenSize: ({ "w": 1920, "h": 1080 })
        focusKey: "drawer"
    }

    HudLayerState {
        id: catcher

        edge: "top-left"
        screenSize: ({ "w": 1920, "h": 1080 })
    }

    FocusScope {
        id: leftRoot

        width: 200
        height: 40
        focus: true

        TextInput {
            id: field

            anchors.fill: parent
            text: "search"
        }
    }

    TextInput {
        id: elsewhere

        y: 100
        width: 200
        height: 40
    }

    HudOrderCheck {
        id: check

        active: false
        lang: "fr"
    }

    SignalSpy {
        id: notices

        target: check
        signalName: "notice"
    }

    TestCase {
        id: testCase

        name: "HudLayer"
        when: windowShown

        function init() {
            HudFocus.owner = "";
            left.atRest = true;
            left.envelope = null;
            IoLog.reset();
            notices.clear();
        }

        function test_grows_at_once_and_shrinks_at_rest() {
            compare(left.asked.w, 1, "folded: 1 px across");
            compare(left.asked.h, 1080, "the screen's height (anchored top and bottom)");
            left.atRest = false;
            left.envelope = { "x": 0, "y": 48, "w": 8, "h": 80 };
            compare(left.asked.w, 16, "the seed, rounded up to 16");
            left.envelope = { "x": -4, "y": 44, "w": 568, "h": 908 };
            compare(left.asked.w, 576, "grows in the same pass");
            left.envelope = { "x": 0, "y": 48, "w": 300, "h": 80 };
            compare(left.asked.w, 576, "never shrinks while it moves");
            left.envelope = null;
            compare(left.asked.w, 576, "folding: still its size");
            left.atRest = true;
            compare(left.asked.w, 1, "at rest, folded: 1 px");
        }

        function test_draws_only_at_the_size_asked() {
            left.atRest = false;
            left.envelope = { "x": 0, "y": 0, "w": 570, "h": 900 };
            left.width = 1;
            left.height = 1080;
            verify(!left.sized, "the compositor's configure is not there yet");
            left.width = 576;
            verify(left.sized);
            left.inputRect = { "x": 8.5, "y": 48, "w": 552, "h": 900 };
            compare(left.region.x, 8);
            compare(left.region.w, 553);
            left.width = 1;
            verify(!left.sized);
            compare(left.region.w, 0, "no input while it is not at its size");
            left.inputRect = null;
        }

        // Split decision 10: in toile's session (hello's hud_resize: toile draws a layer resized while
        // it shows unstretched) the layer draws at every size, each buffer showing its own part of the
        // screen (its place from the size it HAS), and its input region follows that size.
        function test_live_draws_at_every_size_placed_by_its_size() {
            right.live = true;
            right.atRest = false;
            right.envelope = { "x": 1400, "y": 80, "w": 520, "h": 600 };
            right.width = 1;
            right.height = 1080;
            verify(!right.sized, "not at the size asked (a morph waits)");
            verify(right.drawn, "but it draws");
            compare(right.origin.x, 1919, "placed by the size it has");
            right.inputRect = { "x": 1500, "y": 100, "w": 300, "h": 300 };
            compare(right.region.w, 0, "nothing of the panel in its 1 px");
            right.width = 528;
            verify(right.sized && right.drawn);
            compare(right.origin.x, 1392);
            compare(right.region.x, 108);
            compare(right.region.w, 300);
            right.live = false;
            right.width = 1;
            verify(!right.drawn, "without toile's hook: only at the size asked");
            compare(right.region.w, 0);
            right.inputRect = null;
            right.atRest = true;
            right.envelope = null;
        }

        function test_right_and_corner_origins() {
            right.atRest = false;
            right.envelope = { "x": 1400, "y": 80, "w": 520, "h": 600 };
            compare(right.asked.w, 528);
            compare(right.origin.x, 1392, "anchored right: its left edge moves with its size");
            right.atRest = true;
            right.envelope = null;
            compare(right.origin.x, 1919);
            catcher.envelope = { "x": 0, "y": 0, "w": 1920, "h": 1080 };
            compare(catcher.asked.w, 1920);
            compare(catcher.asked.h, 1080);
            catcher.envelope = null;
            compare(catcher.asked.w, 1, "the catcher folds to 1 x 1 at once (atRest)");
            compare(catcher.asked.h, 1);
        }

        function test_one_keyboard_at_a_time() {
            verify(!left.hasKeyboard && !right.hasKeyboard);
            HudFocus.claim("menu");
            verify(left.hasKeyboard && !right.hasKeyboard);
            HudFocus.claim("drawer");
            verify(!left.hasKeyboard && right.hasKeyboard, "the drawer took it from the menu");
            HudFocus.release("menu");
            verify(right.hasKeyboard, "a late release never takes it from the next owner");
            HudFocus.release("drawer");
            verify(!right.hasKeyboard);
            verify(!catcher.hasKeyboard, "no key: never");
            HudFocus.claim("");
            verify(!catcher.hasKeyboard, "the empty owner is nobody");
        }

        // Review M3: the menu gets the keyboard back (the launcher opened over it, then closed): its
        // search field has its focus again; review M1: a folded layer is not ready for a grab.
        function test_the_keyboard_back_gives_the_field_its_focus_back() {
            HudFocus.claim("menu");
            field.forceActiveFocus();
            HudFocus.claim("drawer");
            verify(!field.activeFocus);
            HudFocus.claim("menu");
            verify(field.activeFocus, "the field has its focus back");
            verify(!left.ready, "folded: never ready for a grab");
            left.atRest = false;
            left.envelope = { "x": 0, "y": 0, "w": 570, "h": 900 };
            left.width = 1;
            left.height = 1080;
            verify(!left.ready, "its window not at its size yet");
            left.width = 576;
            verify(left.ready);
        }

        function test_losing_the_keyboard_drops_the_focused_field() {
            HudFocus.claim("menu");
            field.forceActiveFocus();
            verify(field.activeFocus, "the field has the focus");
            HudFocus.claim("drawer");
            verify(!field.activeFocus, "the menu lost the keyboard: its field too");
            // A field elsewhere (another layer's) is left alone.
            HudFocus.claim("menu");
            elsewhere.forceActiveFocus();
            HudFocus.release("menu");
            verify(elsewhere.activeFocus, "not under the layer's root: kept");
        }

        // A select's list that spills past its panel: its rect, per window, while it is open.
        function test_hud_popups_per_window() {
            const a = {}, b = {}, w1 = {}, w2 = {};
            compare(HudPopups.unionIn(w1), null);
            HudPopups.show(a, w1, { "x": 10, "y": 500, "w": 140, "h": 120 });
            HudPopups.show(b, w2, { "x": 0, "y": 0, "w": 5, "h": 5 });
            compare(JSON.stringify(HudPopups.unionIn(w1)), JSON.stringify({ "x": 10, "y": 500, "w": 140, "h": 120 }));
            HudPopups.show(a, w1, { "x": 10, "y": 480, "w": 140, "h": 100 });
            compare(HudPopups.entries.length, 2, "one entry per owner");
            compare(HudPopups.unionIn(w1).y, 480, "moved");
            HudPopups.show(b, w1, { "x": 300, "y": 600, "w": 10, "h": 10 });
            compare(JSON.stringify(HudPopups.unionIn(w1)), JSON.stringify({ "x": 10, "y": 480, "w": 300, "h": 130 }));
            HudPopups.hide(a);
            HudPopups.hide(b);
            compare(HudPopups.unionIn(w1), null);
            HudPopups.show(a, w1, { "x": 0, "y": 0, "w": 0, "h": 4 });
            compare(HudPopups.entries.length, 0, "an empty rect is none");
        }

        function test_order_check_in_order() {
            check._looks = 0;
            check.ordered = false;
            check.checked = false;
            check._verdict(JSON.stringify({ "DP-1": { "levels": { "2": [{ "namespace": "minflair-outside" }, { "namespace": "quickshell" }] } } }));
            verify(check.ordered && check.checked);
            compare(notices.count, 0);
        }

        function test_order_check_out_of_order_says_so() {
            check._looks = 0;
            check.ordered = true;
            check._verdict(JSON.stringify({ "DP-1": { "levels": { "2": [{ "namespace": "quickshell" }, { "namespace": "minflair-outside" }] } } }));
            verify(!check.ordered && check.checked);
            compare(notices.count, 1);
            compare(notices.signalArguments[0][0], "Règles des couches absentes");
        }

        // Made active again (the settings reloaded): three looks afresh, never a final verdict on
        // the first unknown one.
        function test_order_check_counts_afresh_when_active_again() {
            check._looks = 2;
            check.checked = false;
            check.active = true;
            compare(check._looks, 0);
            check._verdict("{}");
            verify(!check.checked, "a first look, not a third");
            check.active = false;
        }

        function test_order_check_looks_again_while_nothing_is_known() {
            check._looks = 0;
            check.checked = false;
            check.ordered = false;
            check._verdict("{}");
            verify(!check.checked, "first look: nothing mapped yet");
            check._verdict("{}");
            verify(!check.checked);
            check._verdict("{}");
            verify(check.checked && !check.ordered, "third look: not ordered, the single layer stays");
            compare(notices.count, 0, "nothing known: no notice");
        }

        function test_order_check_runs_hyprctl() {
            check.checked = false;
            check.active = true;
            tryVerify(() => IoLog.started.length === 1, 3000, "hyprctl started after 1.5 s");
            compare(IoLog.started[0].command.join(" "), "hyprctl -j layers");
            IoLog.started[0].finish(0, JSON.stringify({ "DP-1": { "levels": { "2": [{ "namespace": "minflair-outside" }, { "namespace": "minflair-panel-left" }, { "namespace": "quickshell" }] } } }));
            verify(check.ordered && check.checked);
            check.active = false;
        }
    }
}
