import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Notifications"

// retours-4 L3: a notification's icon sits on its text, whatever the height it is given. The
// Convex capsule gives the content more height than the text needs (its minimum), the bubbles and
// the Island give it its own height: an urgency icon is on the middle of the first line, an app
// icon (as tall as the text) on the text block, in all three.
Item {
    id: scene

    width: 420
    height: 200

    // The capsule's taller slot, and a bubble's slot at the content's own height.
    NotificationDelegateContent {
        id: tall

        width: 380
        height: 76 + 14
        isConvex: true
    }

    NotificationDelegateContent {
        id: hugging

        y: 100
        width: 380
        height: implicitHeight
    }

    TestCase {
        name: "NotifAlign"
        when: windowShown

        function centreIn(item, target) {
            const p = item.mapToItem(target, 0, item.height / 2);
            return p.y;
        }

        function check(delegate, data, what) {
            delegate.notifData = data;
            waitForRendering(delegate);
            const icon = findChild(delegate, "notifIcon");
            const summary = findChild(delegate, "notifSummary");
            const body = findChild(delegate, "notifBody");
            verify(icon && summary && body, "the parts are found");
            const iconMid = centreIn(icon, delegate);
            if (icon.isUrgencyIcon) {
                const first = summary.visible ? summary : body;
                const lineMid = first.mapToItem(delegate, 0, 0).y + delegate.firstLineHeight / 2;
                verify(Math.abs(iconMid - lineMid) <= 1, what + ": urgency icon " + iconMid + " on the first line " + lineMid);
            } else {
                const top = summary.mapToItem(delegate, 0, 0).y;
                const bottom = body.visible ? body.mapToItem(delegate, 0, body.height).y : summary.mapToItem(delegate, 0, summary.height).y;
                verify(Math.abs(iconMid - (top + bottom) / 2) <= 1, what + ": app icon " + iconMid + " on the text block " + (top + bottom) / 2);
            }
        }

        function test_urgency_icon_on_the_first_line() {
            const d = { appName: "App", summary: "Titre", body: "Un message assez long pour tenir sur deux lignes dans la capsule, voire davantage encore", urgency: 1, appIcon: "" };
            check(tall, d, "capsule");
            check(hugging, d, "bubble");
        }

        function test_one_line() {
            const d = { appName: "App", summary: "Titre seul", body: "", urgency: 2, appIcon: "" };
            check(tall, d, "capsule");
            check(hugging, d, "bubble");
        }

        function test_body_only() {
            const d = { appName: "App", summary: "", body: "Corps seul\nsur deux lignes", urgency: 1, appIcon: "" };
            check(tall, d, "capsule");
            check(hugging, d, "bubble");
        }

        function test_app_icon_on_the_text_block() {
            const d = { appName: "App", summary: "Titre", body: "Message", urgency: 1, appIcon: "app" };
            check(tall, d, "capsule");
            check(hugging, d, "bubble");
        }
    }
}
