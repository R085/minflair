import QtQuick
import QtTest
import Quickshell.Io
import "../../../config/quickshell/Core/Components"

// The split HUD's layers: the order check at load (HudOrderCheck), its notice in toile's session
// only.
Item {
    id: scene

    width: 800
    height: 600

    HudOrderCheck {
        id: check

        active: false
        lang: "fr"
        inToile: true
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
            IoLog.reset();
            notices.clear();
        }

        function test_order_check_in_order() {
            check._looks = 0;
            check.ordered = false;
            check.checked = false;
            check._verdict(JSON.stringify({ "DP-1": { "levels": { "2": [{ "namespace": "minflair-outside" }, { "namespace": "quickshell" }] } } }));
            verify(check.ordered && check.checked);
            compare(notices.count, 0);
        }

        function test_order_check_out_of_order_says_so_in_toile() {
            check._looks = 0;
            check.ordered = true;
            check._verdict(JSON.stringify({ "DP-1": { "levels": { "2": [{ "namespace": "quickshell" }, { "namespace": "minflair-outside" }] } } }));
            verify(!check.ordered && check.checked);
            compare(notices.count, 1);
            compare(notices.signalArguments[0][0], "Règles des couches absentes");
            // Outside toile's session (plain Hyprland): a warning only.
            check.inToile = false;
            check._looks = 0;
            check._verdict(JSON.stringify({ "DP-1": { "levels": { "2": [{ "namespace": "quickshell" }, { "namespace": "minflair-outside" }] } } }));
            compare(notices.count, 1, "no notice outside toile");
            check.inToile = true;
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
            check._looks = 0;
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
