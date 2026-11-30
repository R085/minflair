import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Notifications"
import "../../../config/quickshell/Core/Utils/NotifBubbles.js" as Bubbles

// The bubbles in the Convex bar: born from the notch's body (between its flares, under the top of
// the screen), hanging under its bottom in the window's coordinates, following the notch as it grows
// and shrinks, hidden (and out of the input mask) while the notch's panel is open. The geometry is
// ConvexBar's: Bubbles.notchCapsule(centerX, centerWidth, centerHeight, flareW).
Item {
    id: scene

    width: 1920
    height: 1080

    // A stand-in for ConvexBar's centre: the notch, centred, hanging from the top.
    Item {
        id: notch

        readonly property int flareW: 18
        property real centerWidth: 416
        property real centerHeight: 76
        property bool isOverlayActive: false
        readonly property real centerX: Math.round((scene.width - centerWidth) / 2)
    }

    Component {
        id: ndComponent

        QtObject {
            property string notificationId: ""
            property bool popup: true
            property real progress: 1
            property int urgency: 1
            property var locks: ({})

            function lock(scope) {
                const l = Object.assign({}, locks);
                l[scope] = true;
                locks = l;
            }

            function unlock(scope) {
                const l = Object.assign({}, locks);
                delete l[scope];
                locks = l;
            }
        }
    }

    Component {
        id: contentComponent

        Rectangle {
            property var notifData: null

            implicitWidth: 260
            implicitHeight: 60
            color: "steelblue"
        }
    }

    NotificationBubbleStack {
        id: stack

        z: -2
        width: scene.width
        height: 40
        capsuleRect: Bubbles.notchCapsule(notch.centerX, notch.centerWidth, notch.centerHeight, notch.flareW)
        maxBubbleWidth: notch.centerWidth - notch.flareW * 2
        bubbleRadius: 16
        suspended: notch.isOverlayActive
        contentComponent: contentComponent
        openDuration: 200
        closeDuration: 120
        slideDuration: 120
        departureGap: 100
    }

    TestCase {
        property var made: []

        function nd(id, props) {
            const o = ndComponent.createObject(scene, Object.assign({ notificationId: id }, props || {}));
            made.push(o);
            return o;
        }

        function bubble(id) {
            for (let i = 0; i < stack.children.length; i++) {
                const c = stack.children[i];
                if (c.objectName === "bubble_" + id && !c.leaving)
                    return c;
            }
            return null;
        }

        function settle() {
            tryVerify(() => {
                for (let i = 0; i < stack.children.length; i++) {
                    if (stack.children[i].objectName.indexOf("bubble") === 0 && stack.children[i].busy)
                        return false;
                }
                return true;
            }, 3000);
        }

        function cleanup() {
            stack.clear();
            tryVerify(() => {
                for (let i = 0; i < stack.children.length; i++) {
                    if (stack.children[i].objectName.indexOf("bubble_") === 0)
                        return false;
                }
                return true;
            }, 3000);
            for (const o of made)
                o.destroy();
            made = [];
            notch.centerHeight = 76;
            notch.centerWidth = 416;
            notch.isOverlayActive = false;
        }

        name: "NotificationBubblesConvex"
        when: windowShown

        function test_born_from_the_notch_body() {
            stack.push(nd("a"));
            const b = bubble("a");
            const r0 = b.currentRect;
            const bodyLeft = notch.centerX + notch.flareW;
            const bodyRight = notch.centerX + notch.centerWidth - notch.flareW;
            verify(r0.x >= bodyLeft && r0.x + r0.w <= bodyRight, "between the flares");
            verify(r0.y >= 0 && r0.y + r0.h <= notch.centerHeight, "inside the notch, from the top of the screen");
            fuzzyCompare(r0.x + r0.w / 2, 960, 1);
            settle();
            const r = b.currentRect;
            compare(r.y, notch.centerHeight + stack.gap, "just under the notch");
            fuzzyCompare(r.x + r.w / 2, 960, 0.5, "centred under it");
            compare(r.w, 260);
            compare(r.r, 16, "the notch's radius");
            const m = stack.maskRect;
            compare(m.y, notch.centerHeight + stack.gap, "the band in the window's coordinates");
            compare(m.h, 60);
        }

        function test_follows_the_notch() {
            stack.push(nd("a"));
            stack.push(nd("b"));
            settle();
            // The notification of the notch leaves: it shrinks back to the bar's height.
            notch.centerHeight = 40;
            notch.centerWidth = 200;
            settle();
            tryVerify(() => bubble("a").currentRect.y === 40 + stack.gap, 1000);
            const ra = bubble("a").currentRect;
            compare(bubble("b").currentRect.y, ra.y + ra.h + stack.gap);
            compare(stack.maskRect.y, 40 + stack.gap);
            fuzzyCompare(ra.x + ra.w / 2, 960, 0.5);
        }

        function test_hidden_while_the_notch_panel_is_open() {
            stack.push(nd("a"));
            settle();
            notch.isOverlayActive = true;
            compare(stack.maskRect, null, "no click taken under the open panel");
            tryCompare(stack, "opacity", 0, 1000);
            notch.isOverlayActive = false;
            tryCompare(stack, "opacity", 1, 1000);
            verify(stack.maskRect !== null);
        }

        function test_fold_back_into_the_notch() {
            const a = nd("a");
            stack.push(a);
            settle();
            a.popup = false;
            const b = findChild(stack, "bubble_a");
            tryVerify(() => b.busy, 500);
            tryVerify(() => !b.shown || b.currentRect.y + b.currentRect.h <= notch.centerHeight + 0.5, 2000,
                      "it folds into the notch's body");
            tryCompare(stack, "maskRect", null, 2000);
        }
    }
}
