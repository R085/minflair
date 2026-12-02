import QtQuick
import Quickshell.Io
import "../Utils/HudLayer.js" as Hud

// Once a generation is up (1.5 s after load, as shell.qml's singleton guard; a hot reload makes a
// new one), whether Hyprland stacks the split HUD's layers in the order toile's session declares
// (HudLayer.js ORDER, `hyprctl -j layers`): the catcher under the HUD, and so on. Until it says
// `ordered`, and if it never does, the HUD keeps to its single full-screen layer's behaviour (its
// host decides: fail safe). The rules are Minflair's own (config/hypr/windowrules.lua; toile's
// session declares them too for an older installed copy), so out of order means they are missing
// (an installed copy older than the HUD): a warning and a short notice (`notice`, in the OS
// language). Without the rules the order is Quickshell's creation order, which happens to put the
// catcher under the rest: that is checked, not assumed, and the check says ordered then. Up to 3
// looks, 1.5 s apart, while nothing can be said yet (the layers not mapped); afresh each time it
// is made active. Layers created later (a monitor plugged in) are not looked at again. Nothing
// runs afterwards.
Item {
    id: root

    property bool active: true
    property string lang: "en"
    // The layers are in order: the split may be used.
    property bool ordered: false
    // A verdict was reached (ordered or not).
    property bool checked: false
    property int _looks: 0

    signal notice(string text)

    onActiveChanged: {
        if (root.active)
            root._looks = 0;

    }

    function _verdict(text) {
        const v = Hud.orderVerdict(text);
        root._looks++;
        if (!v.known && root._looks < 3) {
            retry.restart();
            return ;
        }
        root.ordered = v.ok;
        root.checked = true;
        if (v.ok)
            return ;

        console.warn("Minflair: the HUD's layers are not in the order toile's session declares (" + (v.known ? "out of order" : "not found") + "); the HUD keeps its single layer's behaviour");
        if (v.known)
            root.notice(Hud.orderNotice(root.lang));

    }

    Timer {
        id: retry

        interval: 1500
        running: root.active
        onTriggered: query.running = true
    }

    Process {
        id: query

        command: ["hyprctl", "-j", "layers"]
        onExited: root._verdict(output.text)

        stdout: StdioCollector {
            id: output
        }

    }

}
